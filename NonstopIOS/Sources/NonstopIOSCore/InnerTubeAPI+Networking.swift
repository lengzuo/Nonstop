import CryptoKit
import Foundation
import os

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let tubeLog = Logger(subsystem: appSubsystem, category: "InnerTube")

private enum PagePattern {
    static let visitorData = [
        TextPattern(#"\"VISITOR_DATA\"\s*:\s*\"([^\"]+)\""#),
        TextPattern(#"\"visitorData\"\s*:\s*\"([^\"]+)\""#),
    ]
    static let signatureTimestamp = TextPattern(#""STS"\s*:\s*(\d+)"#)
}

/// Extracts the visitor identifier embedded in a YouTube watch page.
/// YouTube currently emits either the uppercase ytcfg key or lower-camel JSON key.
func extractYouTubeVisitorData(from html: String) -> String? {
    for pattern in PagePattern.visitorData {
        guard let encodedValue = pattern.firstCapture(in: html) else { continue }
        let quotedJSON = Data("\"\(encodedValue)\"".utf8)
        let value =
            (try? JSONDecoder().decode(String.self, from: quotedJSON))
            ?? encodedValue.replacingOccurrences(of: #"\u003d"#, with: "=")
        if !value.isEmpty { return value }
    }
    return nil
}

// MARK: - Networking

extension InnerTubeAPI {

    // MARK: - YouTube webpage session seeding

    /// Establishes the same anonymous YouTube session that current yt-dlp creates
    /// before its JS-less VisionOS player request. The watch-page response seeds
    /// youtube.com cookies and exposes visitorData required to avoid false
    /// `LOGIN_REQUIRED` bot-detection responses on otherwise public videos.
    func seedVisionOSSession(videoId: String) async {
        var components = URLComponents(string: "https://www.youtube.com/watch")!
        components.queryItems = [
            URLQueryItem(name: "v", value: videoId),
            URLQueryItem(name: "bpctr", value: "9999999999"),
            URLQueryItem(name: "has_verified", value: "1"),
        ]
        guard let url = components.url else { return }

        if let consentCookie = HTTPCookie(properties: [
            .domain: ".youtube.com",
            .path: "/",
            .name: "SOCS",
            .value: "CAI",
            .secure: true,
            .expires: Date(timeIntervalSinceNow: 365 * 24 * 60 * 60),
        ]) {
            HTTPCookieStorage.shared.setCookie(consentCookie)
        }

        var request = URLRequest(
            url: url, cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 15)
        request.setValue(InnerTubeClients.WebSafari.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        guard let (data, response) = try? await session.data(for: request),
            let http = response as? HTTPURLResponse,
            (200..<300).contains(http.statusCode),
            let html = String(data: data, encoding: .utf8)
        else { return }

        if let value = extractYouTubeVisitorData(from: html) {
            visitorData = value
            tubeLog.notice("VisionOS session seeded (visitorData len=\(value.count, privacy: .public))")
            return
        }
        tubeLog.notice("VisionOS session watch page loaded without visitorData")
    }

    // MARK: - signatureTimestamp fetch

    /// Returns the current YouTube player `signatureTimestamp` (STS), fetching and
    /// caching it from YouTube's homepage if not already stored or if the cache has
    /// expired (TTL = 1 hour). The STS is required by the TV authenticated player
    /// request to validate the player JS version — YouTube returns
    /// "The page needs to be reloaded" when it is absent or stale.
    /// Returns `nil` silently on network failure so callers can proceed without it.
    func fetchSignatureTimestampIfNeeded() async -> Int? {
        if let sts = signatureTimestamp,
            let fetchedAt = signatureTimestampFetchedAt,
            Date().timeIntervalSince(fetchedAt) < 3600
        {
            return sts
        }
        guard let url = URL(string: "https://www.youtube.com/") else { return nil }
        do {
            let (data, _) = try await session.data(from: url)
            // "STS" appears at byte ~606 KB in YouTube's homepage — scan the full page.
            guard let html = String(data: data, encoding: .utf8) else { return nil }
            guard let sts = PagePattern.signatureTimestamp.firstCapture(in: html).flatMap(Int.init)
            else {
                tubeLog.error("⚠️ signatureTimestamp: pattern not found in homepage response")
                return nil
            }
            signatureTimestamp = sts
            signatureTimestampFetchedAt = Date()
            tubeLog.notice("Fetched signatureTimestamp (STS): \(sts, privacy: .public)")
            return sts
        } catch {
            tubeLog.error("⚠️ signatureTimestamp fetch failed: \(error)")
            return nil
        }
    }

    // MARK: - Body builders

    func makeBody(
        client: [String: Any], continuationToken: String? = nil, includeVisitorData: Bool = false,
        includePoToken: Bool = false
    ) -> [String: Any] {
        var body: [String: Any] = ["context": client]
        if let token = continuationToken {
            body["continuation"] = token
        }
        if includeVisitorData, let visitor = visitorData {
            body["visitorData"] = visitor
        }
        if includePoToken, let pot = poToken {
            body["serviceIntegrityDimensions"] = ["poToken": pot]
        }
        return body
    }

    // MARK: - Attestation

    /// Fetches a proof-of-origin token from att/get for the signed-in TV client. The TV player
    /// request sends it as `serviceIntegrityDimensions.poToken`, and YouTube may then return
    /// `hlsManifestUrl` or adaptive URLs instead of a SABR-only response. Returns nil on failure.
    func fetchAttestationToken(videoId: String) async -> String? {
        guard let token = authToken else { return nil }
        var client = (tvClientContext["client"] as? [String: Any]) ?? [:]
        if let visitorData { client["visitorData"] = visitorData }
        let body: [String: Any] = [
            "context": ["client": client],
            "contentBindingContext": ["videoId": videoId],
        ]
        let endpoint = InnerTubeEndpoint(
            path: "att/get", host: .googleAPIs, client: .tv, key: nil, auth: .bearer(token), timeout: 8)
        guard let json = try? await send(endpoint, body: body),
            let attestation = json["attestationToken"] as? String, !attestation.isEmpty
        else {
            tubeLog.notice("att/get: no attestationToken")
            return nil
        }
        return attestation
    }

    // MARK: - Transport

    func postPlayer(body: [String: Any]) async throws -> [String: Any] {
        try await send(InnerTubeEndpoint(path: "player", host: .googleAPIs, client: .iOS), body: body)
    }

    /// YouTube may return an HLS manifest, and URLs without `rqh=1`, that it withholds from
    /// `postPlayer` (for example for videos with embedding disabled).
    func postPlayerAuthenticated(body: [String: Any]) async throws -> [String: Any] {
        guard let token = authToken else { return try await postPlayer(body: body) }
        return try await send(
            InnerTubeEndpoint(path: "player", host: .googleAPIs, client: .iOS, key: nil, auth: .bearer(token)),
            body: body)
    }

    /// Exempt from the `rqh=1` PO-token check (yt-dlp). Without Origin and the visitor header,
    /// YouTube answers LOGIN_REQUIRED as bot detection.
    func postAndroidVR(body: [String: Any]) async throws -> [String: Any] {
        try await send(
            InnerTubeEndpoint(
                path: "player", client: .androidVR, key: .androidVR, isCompact: true, visitorData: visitorData),
            body: body)
    }

    func postVisionOS(body: [String: Any]) async throws -> [String: Any] {
        try await send(
            InnerTubeEndpoint(path: "player", client: .visionOS, isCompact: true, visitorData: visitorData),
            body: body)
    }

    func postAndroid(endpoint: String, body: [String: Any]) async throws -> [String: Any] {
        try await send(InnerTubeEndpoint(path: endpoint, host: .googleAPIs, client: .android), body: body)
    }

    func post(endpoint: String, body: [String: Any], useAuth: Bool = false) async throws -> [String: Any] {
        let token = useAuth ? authToken : nil
        return try await send(
            InnerTubeEndpoint(
                path: endpoint, client: .web, key: token == nil ? .web : nil, auth: .renewable(token)),
            body: body)
    }

    /// Adaptive URLs from WEB_CREATOR need no `pot=`. YouTube answers LOGIN_REQUIRED without a
    /// sign-in, and googleapis.com answers 400 for this client.
    func postWebCreator(body: [String: Any]) async throws -> [String: Any] {
        try await send(
            InnerTubeEndpoint(path: "player", client: .webCreator, auth: webAuth(allowsBearer: true)), body: body)
    }

    func postTVEmbedded(body: [String: Any]) async throws -> [String: Any] {
        try await send(InnerTubeEndpoint(path: "player", client: .webEmbedded), body: body)
    }

    /// Returns `hlsManifestUrl` without a PO token for more videos than the embedded client.
    /// www.youtube.com answers 400 for a Bearer token here.
    func postMWEB(body: [String: Any]) async throws -> [String: Any] {
        try await send(InnerTubeEndpoint(path: "player", client: .mobileWeb), body: body)
    }

    /// Returns `hlsManifestUrl` for videos that cannot be embedded. With SAPISID, the adaptive
    /// URLs also need no `pot=`.
    ///
    /// `visitorIdOverride` must equal `context.client.visitorData` in the body and the identifier
    /// of the BotGuard token, or the CDN rejects the URLs. `allowBearerFallback` is only for the
    /// tracking-URL request: www.youtube.com answers 400 for the TV token, which breaks playback
    /// (PR #129).
    func postWebSafari(
        body: [String: Any], visitorIdOverride: String? = nil, allowBearerFallback: Bool = false
    ) async throws -> [String: Any] {
        try await send(
            InnerTubeEndpoint(
                path: "player", client: .webSafari, auth: webAuth(allowsBearer: allowBearerFallback),
                visitorData: visitorIdOverride ?? visitorData),
            body: body)
    }

    /// For a signed-in user, YouTube returns adaptive URLs without `rqh=1`, which need no PO token.
    func postWebAuthenticated(body: [String: Any]) async throws -> [String: Any] {
        guard let token = authToken else { throw APIError.notAuthenticated }
        return try await send(
            InnerTubeEndpoint(
                path: "player", client: .webChrome, auth: .webBearer(token), visitorData: visitorData),
            body: body)
    }

    /// FE* category IDs need the TV client, but googleapis.com answers 400 for them without a token.
    func postTVCategory(endpoint: String, body: [String: Any]) async throws -> [String: Any] {
        try await send(InnerTubeEndpoint(path: endpoint, client: .tv), body: body)
    }

    /// The token of the TV device-code sign-in belongs to this client. The WEB client answers 400
    /// for it.
    func postTV(
        endpoint: String,
        body: [String: Any],
        useAuth: Bool = true,
        explicitBearerToken: String? = nil
    ) async throws -> [String: Any] {
        let token = explicitBearerToken ?? (useAuth ? authToken : nil)
        return try await send(
            InnerTubeEndpoint(
                path: endpoint, host: .googleAPIs, client: .tv, key: token == nil ? .web : nil,
                auth: .renewable(token)),
            body: body)
    }

    private func webAuth(allowsBearer: Bool) -> InnerTubeEndpoint.Auth {
        if let sapisid { return .sapisid(sapisid) }
        if allowsBearer, let authToken { return .webBearer(authToken) }
        return .none
    }

    private func send(_ endpoint: InnerTubeEndpoint, body: [String: Any]) async throws -> [String: Any] {
        let request = try urlRequest(for: endpoint, body: body)
        let label = "/\(endpoint.path) [\(endpoint.client.label)]"
        let videoId = body["videoId"] as? String ?? "-"
        tubeLog.notice(
            "POST \(label, privacy: .public) videoId=\(videoId, privacy: .public) auth=\(endpoint.auth.label, privacy: .public)"
        )

        let (data, response): (Data, URLResponse)
        if case .renewable(let token) = endpoint.auth {
            (data, response) = try await dataRenewingRejectedToken(for: request, token: token)
        } else {
            (data, response) = try await session.data(for: request)
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            tubeLog.error(
                "❌ HTTP \(status, privacy: .public) for \(label, privacy: .public) \(Self.errorSummary(data), privacy: .public)"
            )
            throw APIError.httpError(status)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            tubeLog.error("❌ Non-dictionary JSON root for \(label, privacy: .public)")
            throw APIError.decodingError("Root JSON is not a dictionary")
        }
        if json["error"] != nil {
            tubeLog.error("❌ API error in \(label, privacy: .public) \(Self.errorSummary(data), privacy: .public)")
        } else {
            let topKeys = Array(json.keys.prefix(6))
            tubeLog.notice(
                "✅ \(label, privacy: .public) HTTP \(status, privacy: .public) keys: \(topKeys, privacy: .public)")
        }
        return json
    }

    private func urlRequest(for endpoint: InnerTubeEndpoint, body: [String: Any]) throws -> URLRequest {
        let base = endpoint.host == .youTube ? baseURL : playerBaseURL
        var components = URLComponents(
            url: base.appendingPathComponent(endpoint.path), resolvingAgainstBaseURL: false)
        var query: [URLQueryItem] = []
        if let key = endpoint.key {
            query.append(URLQueryItem(name: "key", value: key == .web ? apiKey : androidVRAPIKey))
        }
        if endpoint.isCompact { query.append(URLQueryItem(name: "prettyPrint", value: "false")) }
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw APIError.invalidURL(endpoint.path) }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        if let timeout = endpoint.timeout { request.timeoutInterval = timeout }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(endpoint.client.nameID, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(endpoint.client.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        if let userAgent = endpoint.client.userAgent {
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        }
        if endpoint.host == .youTube { request.setValue("https://www.youtube.com", forHTTPHeaderField: "Origin") }
        if let visitorData = endpoint.visitorData {
            request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }
        authorize(&request, with: endpoint.auth)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private func authorize(_ request: inout URLRequest, with auth: InnerTubeEndpoint.Auth) {
        switch auth {
        case .none, .renewable(nil):
            return
        case .bearer(let token), .renewable(let token?):
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        case .webBearer(let token):
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("0", forHTTPHeaderField: "X-Goog-AuthUser")
        case .sapisid(let sapisid):
            request.setValue(Self.sapisidhash(sapisid: sapisid), forHTTPHeaderField: "Authorization")
            request.setValue("1", forHTTPHeaderField: "X-Origin")
        }
        activeChannel.apply(to: &request)
    }

    private static func errorSummary(_ data: Data) -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let error = json["error"] as? [String: Any]
        else { return String(data: data.prefix(120), encoding: .utf8) ?? "(non-utf8)" }
        let message = (error["message"] as? String ?? "").prefix(120)
        return "code=\(error["code"] ?? "") status=\(error["status"] ?? "") msg=\(message)"
    }
}

// MARK: - SAPISIDHASH helper

extension InnerTubeAPI {

    /// Computes the SAPISIDHASH Authorization header value for www.youtube.com web-client requests.
    ///
    /// Format: `SAPISIDHASH {timestamp}_{sha1("{timestamp} {SAPISID} {origin}")}`
    ///
    /// This is the auth scheme used by YouTube's web frontend and mirrored by yt-dlp.
    /// Pass the result directly as the `Authorization` header value.
    static func sapisidhash(
        sapisid: String,
        origin: String = "https://www.youtube.com"
    ) -> String {
        let ts = Int(Date().timeIntervalSince1970)
        let payload = "\(ts) \(sapisid) \(origin)"
        let digest = Insecure.SHA1.hash(data: Data(payload.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "SAPISIDHASH \(ts)_\(hex)"
    }
}

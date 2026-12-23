import Foundation
import Testing

@testable import NonstopIOSCore

private final class RecordingURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var requests: [URLRequest] = []

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requests.append(request)
        guard let url = request.url,
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private extension InnerTubeAPI {
    func seed(visitorData: String?) { self.visitorData = visitorData }
}

/// YouTube rejects a client whose host, key or headers do not match, so each client's request is
/// compared as a whole.
@Suite("InnerTube request of each client", .serialized)
struct InnerTubeRequestTests {
    private static let web = "https://www.youtube.com/youtubei/v1/"
    private static let googleAPIs = "https://youtubei.googleapis.com/youtubei/v1/"
    private static let key = "key=AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8"  // gitleaks:allow
    private static let androidVRKey = "key=AIzaSyDCU8mBbAkSfXX4txZFpEpPEBoAOUMCxkU"  // gitleaks:allow

    private struct Sent: Equatable {
        let url: String
        let headers: [String: String]
    }

    private func sent(
        token: String? = nil, sapisid: String? = nil, visitorData: String? = nil,
        by send: (isolated InnerTubeAPI) async throws -> Void
    ) async throws -> Sent {
        RecordingURLProtocol.requests = []
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RecordingURLProtocol.self]
        let channel = ActiveChannel()
        channel.set(pageId: "page")
        let api = InnerTubeAPI(
            authToken: token, session: URLSession(configuration: config), activeChannel: channel)
        await api.setSAPISID(sapisid)
        await api.seed(visitorData: visitorData)
        try await send(api)
        let request = try #require(RecordingURLProtocol.requests.last)
        #expect(request.httpMethod == "POST")
        var headers = request.allHTTPHeaderFields ?? [:]
        #expect(headers.removeValue(forKey: "Content-Type") == "application/json")
        headers["Content-Length"] = nil
        if headers["Authorization"]?.hasPrefix("SAPISIDHASH ") == true { headers["Authorization"] = "SAPISIDHASH" }
        return Sent(url: request.url?.absoluteString ?? "", headers: headers)
    }

    private func headers(
        _ nameID: String, _ version: String, userAgent: String? = nil, origin: Bool = false,
        _ extra: [String: String] = [:]
    ) -> [String: String] {
        var headers = ["X-YouTube-Client-Name": nameID, "X-YouTube-Client-Version": version]
        headers["User-Agent"] = userAgent
        if origin { headers["Origin"] = "https://www.youtube.com" }
        return headers.merging(extra) { $1 }
    }

    private let bearer = ["Authorization": "Bearer t", "X-Goog-Pageid": "page"]
    private let webBearer = ["Authorization": "Bearer t", "X-Goog-Pageid": "page", "X-Goog-AuthUser": "0"]
    private let sapisidAuth = ["Authorization": "SAPISIDHASH", "X-Goog-Pageid": "page", "X-Origin": "1"]
    private let visitor = ["X-Goog-Visitor-Id": "v"]

    @Test("iOS uses the googleapis host, with a key or with a Bearer token")
    func iOS() async throws {
        typealias Client = InnerTubeClients.iOS
        let plain = headers(Client.nameID, Client.version, userAgent: Client.userAgent)
        #expect(
            try await sent(token: "t") { _ = try await $0.postPlayer(body: [:]) }
                == Sent(url: Self.googleAPIs + "player?" + Self.key, headers: plain))
        #expect(
            try await sent { _ = try await $0.postPlayerAuthenticated(body: [:]) }
                == Sent(url: Self.googleAPIs + "player?" + Self.key, headers: plain))
        #expect(
            try await sent(token: "t") { _ = try await $0.postPlayerAuthenticated(body: [:]) }
                == Sent(url: Self.googleAPIs + "player", headers: plain.merging(bearer) { $1 }))
    }

    @Test("Android uses the googleapis host")
    func android() async throws {
        typealias Client = InnerTubeClients.Android
        #expect(
            try await sent(token: "t", visitorData: "v") {
                _ = try await $0.postAndroid(endpoint: "player", body: [:])
            }
                == Sent(
                    url: Self.googleAPIs + "player?" + Self.key,
                    headers: headers(Client.nameID, Client.version, userAgent: Client.userAgent)))
    }

    @Test("Android VR and visionOS send the visitor and no sign-in")
    func headsets() async throws {
        typealias Oculus = InnerTubeClients.AndroidVR
        typealias Vision = InnerTubeClients.VisionOS
        #expect(
            try await sent(token: "t", visitorData: "v") { _ = try await $0.postAndroidVR(body: [:]) }
                == Sent(
                    url: Self.web + "player?" + Self.androidVRKey + "&prettyPrint=false",
                    headers: headers(Oculus.nameID, Oculus.version, userAgent: Oculus.userAgent, origin: true, visitor))
        )
        #expect(
            try await sent(token: "t", visitorData: "v") { _ = try await $0.postVisionOS(body: [:]) }
                == Sent(
                    url: Self.web + "player?" + Self.key + "&prettyPrint=false",
                    headers: headers(
                        Vision.nameID, Vision.version, userAgent: Vision.userAgent, origin: true, visitor)))
    }

    @Test("WEB sends a key only without a token")
    func web() async throws {
        typealias Client = InnerTubeClients.Web
        let plain = headers(Client.nameID, Client.version, origin: true)
        #expect(
            try await sent(token: "t", visitorData: "v") { _ = try await $0.post(endpoint: "search", body: [:]) }
                == Sent(url: Self.web + "search?" + Self.key, headers: plain))
        #expect(
            try await sent(token: "t") { _ = try await $0.post(endpoint: "search", body: [:], useAuth: true) }
                == Sent(url: Self.web + "search", headers: plain.merging(bearer) { $1 }))
    }

    @Test("WEB_CREATOR prefers the cookie sign-in to the token")
    func webCreator() async throws {
        typealias Client = InnerTubeClients.WebCreator
        let url = Self.web + "player?" + Self.key
        let userAgent =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36,gzip(gfe)"
        let plain = headers(Client.nameID, Client.version, userAgent: userAgent, origin: true)
        #expect(
            try await sent(visitorData: "v") { _ = try await $0.postWebCreator(body: [:]) }
                == Sent(url: url, headers: plain))
        #expect(
            try await sent(token: "t") { _ = try await $0.postWebCreator(body: [:]) }
                == Sent(url: url, headers: plain.merging(webBearer) { $1 }))
        #expect(
            try await sent(token: "t", sapisid: "s") { _ = try await $0.postWebCreator(body: [:]) }
                == Sent(url: url, headers: plain.merging(sapisidAuth) { $1 }))
    }

    @Test("Embedded and mobile web send no sign-in")
    func embeddedAndMobileWeb() async throws {
        typealias Embedded = InnerTubeClients.TVEmbedded
        typealias Mobile = InnerTubeClients.MWEB
        let url = Self.web + "player?" + Self.key
        #expect(
            try await sent(token: "t", visitorData: "v") { _ = try await $0.postTVEmbedded(body: [:]) }
                == Sent(
                    url: url,
                    headers: headers(
                        Embedded.nameID, Embedded.version, userAgent: InnerTubeClients.Web.userAgent, origin: true)))
        #expect(
            try await sent(token: "t", visitorData: "v") { _ = try await $0.postMWEB(body: [:]) }
                == Sent(
                    url: url, headers: headers(Mobile.nameID, Mobile.version, userAgent: Mobile.userAgent, origin: true)
                ))
    }

    @Test("Safari web sends a token only when the caller allows it")
    func webSafari() async throws {
        typealias Client = InnerTubeClients.WebSafari
        let url = Self.web + "player?" + Self.key
        let plain = headers(Client.nameID, Client.version, userAgent: Client.userAgent, origin: true)
        #expect(
            try await sent(token: "t", visitorData: "v") { _ = try await $0.postWebSafari(body: [:]) }
                == Sent(url: url, headers: plain.merging(visitor) { $1 }))
        #expect(
            try await sent(token: "t", visitorData: "v") {
                _ = try await $0.postWebSafari(body: [:], visitorIdOverride: "o", allowBearerFallback: true)
            }
                == Sent(
                    url: url, headers: plain.merging(webBearer) { $1 }.merging(["X-Goog-Visitor-Id": "o"]) { $1 }))
        #expect(
            try await sent(token: "t", sapisid: "s") { _ = try await $0.postWebSafari(body: [:]) }
                == Sent(url: url, headers: plain.merging(sapisidAuth) { $1 }))
    }

    @Test("Signed-in WEB sends the token, the account index and the visitor")
    func webAuthenticated() async throws {
        typealias Client = InnerTubeClients.Web
        #expect(
            try await sent(token: "t", visitorData: "v") { _ = try await $0.postWebAuthenticated(body: [:]) }
                == Sent(
                    url: Self.web + "player?" + Self.key,
                    headers: headers(
                        Client.nameID, Client.version, userAgent: Client.userAgent, origin: true,
                        webBearer.merging(visitor) { $1 })))
        await #expect(throws: APIError.self) {
            try await sent { _ = try await $0.postWebAuthenticated(body: [:]) }
        }
    }

    @Test("TV uses the googleapis host, and www.youtube.com for categories")
    func tv() async throws {
        typealias Client = InnerTubeClients.TV
        let plain = headers(Client.nameID, Client.version)
        #expect(
            try await sent(token: "t") { _ = try await $0.postTV(endpoint: "browse", body: [:]) }
                == Sent(url: Self.googleAPIs + "browse", headers: plain.merging(bearer) { $1 }))
        #expect(
            try await sent(token: "t") { _ = try await $0.postTV(endpoint: "browse", body: [:], useAuth: false) }
                == Sent(url: Self.googleAPIs + "browse?" + Self.key, headers: plain))
        #expect(
            try await sent(token: "t") { _ = try await $0.postTVCategory(endpoint: "browse", body: [:]) }
                == Sent(
                    url: Self.web + "browse?" + Self.key, headers: headers(Client.nameID, Client.version, origin: true))
        )
        #expect(
            try await sent(token: "t") { _ = await $0.fetchAttestationToken(videoId: "x") }
                == Sent(url: Self.googleAPIs + "att/get", headers: plain.merging(bearer) { $1 }))
    }
}

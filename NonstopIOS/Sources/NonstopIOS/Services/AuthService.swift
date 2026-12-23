import Foundation
import NonstopIOSCore
import Observation
import os

#if canImport(WebKit)
import WebKit
#endif

let authLog = CrashlyticsLogger(category: "Auth")

// MARK: - AuthService
//
// Google OAuth 2.0 **Device Authorization Grant** flow (RFC 8628).
//
// Mirrors exactly how the Android Nonstop app authenticates:
//  1. Fetch client_id / client_secret by scraping YouTube's own base.js
//     (see YouTubeClientCredentialsFetcher in NonstopIOSCore).
//  2. POST to https://oauth2.googleapis.com/device/code → get user_code +
//     verification_url (youtube.com/activate).
//  3. Show the user_code on-screen so the user can enter it at
//     https://youtube.com/activate on any device.
//  4. Poll https://oauth2.googleapis.com/token every `interval` seconds until
//     the user approves or cancels.
//
// No redirect URI, no registered client ID.

@MainActor
@Observable
public final class AuthService {

    // MARK: - Observable state

    public internal(set) var isSignedIn: Bool = false
    public internal(set) var accountName: String?
    public internal(set) var accountAvatarURL: URL?
    /// Every channel of the signed-in account (primary + Brand Accounts), from accounts_list.
    public internal(set) var channels: [YouTubeChannel] = []
    /// Selected Brand Account; nil = primary account. Mirrored into ActiveChannel.shared.
    public internal(set) var activePageId: String?
    public var error: Error?

    /// Non-nil while waiting for the user to enter the code at youtube.com/activate.
    /// `internal(set)` so extension files (e.g. AuthService+DeviceFlow) can clear it.
    public internal(set) var pendingActivation: ActivationInfo?

    // MARK: - ActivationInfo

    public struct ActivationInfo: Sendable {
        /// The short code the user types at youtube.com/activate (e.g. "ABCD-1234").
        public let userCode: String
        /// Typically https://yt.be/activate (as used by the Android Nonstop client).
        public let verificationURL: URL
        /// When this activation attempt expires.
        public let expiresAt: Date
    }

    // MARK: - Internal state
    // Properties below are `internal` (no keyword) so extension files in this
    // module can read and write them without going through private accessors.

    public internal(set) var accessToken: String?
    /// YouTube.com SAPISID cookie value obtained via the OAuthLogin/MergeSession flow.
    /// Used by InnerTubeAPI.postWebCreator to compute the SAPISIDHASH Authorization header.
    /// Set asynchronously after TV device sign-in completes; nil when signed out or not yet fetched.
    public internal(set) var sapisid: String?
    /// Numeric Google Account ID (GAIA "sub" claim) extracted from the OpenID Connect id_token
    /// or from tokeninfo when `openid` scope is present. Required by the Chromium-style Multilogin
    /// endpoint (Authorization: MultiBearer {token}:{gaiaId}).
    public internal(set) var gaiaId: String?
    var refreshToken: String?
    var tokenExpiry: Date?
    var pollTask: Task<Void, Never>?

    let dependencies: AuthDependencies
    // `openid` scope: required so that the token exchange response includes an id_token whose
    // `sub` claim is the numeric Gaia ID. Google's current Multilogin endpoint uses
    // `Authorization: MultiBearer {token}:{gaiaId}` and requires the numeric Gaia ID.
    // `youtube` scope: accepted by Google's Multilogin endpoint.
    // `gdata` + `youtube-paid-content`: backwards compatibility with existing TV API calls.
    // `accounts.reauth` scope was tested (Decision 15/16) and confirmed NOT grantable by the
    // YouTube TV device-code client — Google returns non-2xx on the /device/code request and
    // sign-in fails entirely. Removed. The Multilogin path remains blocked.
    var scope =
        "openid http://gdata.youtube.com https://www.googleapis.com/auth/youtube-paid-content https://www.googleapis.com/auth/youtube"
    private var tokenRefreshTask: Task<Void, Never>?
    var refreshInFlight: Task<String, any Error>?
    /// Changes at each sign-out. A refresh applies its result only if this value did not change.
    var sessionGeneration = 0

    // State persisted across foreground/background transitions so that the
    // poll loop can be restarted without re-requesting a device code.
    private var currentDeviceCode: String?
    private var currentInterval: TimeInterval = 5
    private var currentCreds: YouTubeClientCredentials?
    private var isSigningIn: Bool = false

    public let tokenManager: TokenManager

    // MARK: - Static endpoint URLs (known-valid literals)

    static let deviceCodeURL = URL(string: "https://oauth2.googleapis.com/device/code")!
    static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!
    static let accountsListURL = URL(string: "https://www.youtube.com/youtubei/v1/account/accounts_list")!

    public convenience init() {
        self.init(tokenManager: TokenManager(), dependencies: .live())
    }

    init(tokenManager: TokenManager, dependencies: AuthDependencies) {
        self.tokenManager = tokenManager
        self.dependencies = dependencies
        loadFromKeychain()
        Task { [weak self] in
            await AccessTokenRenewal.shared.setHandler { [weak self] rejectedToken in
                await self?.renewedAccessToken(replacing: rejectedToken)
            }
        }
        // UI-testing override: treat the session as signed-in so the home feed
        // renders its full shelves (including the injected Shorts row) without
        // requiring real keychain credentials.
        if ProcessInfo.processInfo.arguments.contains("--uitesting-signed-in") {
            isSignedIn = true
        }
        // If already signed in but no account info (e.g. stored before the
        // fetchUserInfo fix), refresh it silently in the background.
        if isSignedIn && accountName == nil {
            Task {
                do { try await fetchUserInfo() } catch {
                    authLog.error("fetchUserInfo on init failed: \(String(describing: error))")
                }
            }
        }
        // UI-testing override: wipe all auth state (in-memory + keychain +
        // cookies) and immediately begin a device-code sign-in. Used by the
        // TOSPlayerIOSUITests one-time setup script — the simulator's prior
        // sign-in cookies were stale server-side, and the test needs a fresh
        // `__Secure-YT_TVFAS` to pass. The test runner reads the userCode from
        // the device log, shows it to the user, the user enters it at
        // youtube.com/activate on a real device, and the sign-in completes.
        if ProcessInfo.processInfo.arguments.contains("--uitesting-trigger-sign-in") {
            Task { @MainActor in
                self.clearAllForTest()
                await self.beginSignIn()
            }
        }
    }

    // MARK: - Public API

    /// Step 1 – request a device code and expose the user_code for display.
    /// Call this when the user taps "Sign in".
    public func beginSignIn() async {
        guard !isSigningIn else {
            authLog.notice("beginSignIn() — already in progress, ignoring duplicate call")
            return
        }
        isSigningIn = true
        defer { isSigningIn = false }
        pollTask?.cancel()
        error = nil
        pendingActivation = nil
        authLog.notice("beginSignIn() — fetching credentials…")

        let creds = await dependencies.credentials()
        authLog.notice("Using clientId: \(creds.clientId)")

        do {
            let deviceResponse = try await retryWithBackoff { [self] in
                try await requestDeviceCode(creds: creds)
            }
            authLog.notice(
                "✅ Got device code. userCode=\(deviceResponse.userCode) expiresIn=\(deviceResponse.expiresIn)s interval=\(deviceResponse.interval)s"
            )
            let expiresAt = Date().addingTimeInterval(TimeInterval(deviceResponse.expiresIn))
            let fallbackURL = URL(string: "https://yt.be/activate") ?? URL(string: "https://youtube.com/activate")!
            let verURL = URL(string: deviceResponse.verificationURL) ?? fallbackURL

            pendingActivation = ActivationInfo(
                userCode: deviceResponse.userCode,
                verificationURL: verURL,
                expiresAt: expiresAt
            )

            // Step 2 – start polling in the background
            let interval = max(TimeInterval(deviceResponse.interval), 5)
            currentDeviceCode = deviceResponse.deviceCode
            currentInterval = interval
            currentCreds = creds
            pollTask = Task { [weak self] in
                await self?.pollForToken(
                    deviceCode: deviceResponse.deviceCode,
                    interval: interval,
                    creds: creds)
            }
        } catch {
            authLog.error("❌ beginSignIn error: \(String(describing: error))")
            self.error = error
        }
    }

    /// Cancel an in-progress activation.
    public func cancelSignIn() {
        pollTask?.cancel()
        pollTask = nil
        pendingActivation = nil
        currentDeviceCode = nil
        currentCreds = nil
    }

    /// Call when the app returns to the foreground while a sign-in is in progress.
    public func handleForeground() {
        if isSignedIn {
            Task { await refreshIfNeeded() }
            return
        }
        guard accessToken == nil else { return }
        guard let pending = pendingActivation, pending.expiresAt > Date() else { return }
        guard let deviceCode = currentDeviceCode, let creds = currentCreds else { return }
        authLog.notice("handleForeground() — restarting poll immediately")
        pollTask?.cancel()
        let interval = currentInterval
        pollTask = Task { [weak self] in
            await self?.pollForToken(
                deviceCode: deviceCode,
                interval: interval,
                creds: creds,
                pollImmediately: true)
        }
    }

    /// Refreshes the access token now if it has expired or will expire within `AuthTuning.refreshLeadTime`.
    /// Safe to call on every app-active transition. No-op when not signed in.
    public func refreshIfNeeded() async {
        guard isSignedIn, let expiry = tokenExpiry else { return }
        guard expiry.timeIntervalSinceNow < AuthTuning.refreshLeadTime else { return }
        authLog.notice("refreshIfNeeded() — token expires soon, refreshing")
        do {
            _ = try await refreshedAccessToken()
        } catch {
            authLog.error("refreshIfNeeded() failed: \(String(describing: error))")
        }
    }

    public func signOut() {
        pollTask?.cancel()
        pollTask = nil
        tokenRefreshTask?.cancel()
        tokenRefreshTask = nil
        abandonRefreshInFlight()
        accessToken = nil
        sapisid = nil
        refreshToken = nil
        tokenExpiry = nil
        accountName = nil
        accountAvatarURL = nil
        resetChannels()
        isSignedIn = false
        pendingActivation = nil
        clearKeychain()
    }

    /// Clears the in-memory auth session without touching the keychain.
    /// Used by `--uitesting-sign-out` so UI tests can verify signed-out UI on a
    /// simulator that has real credentials stored in the keychain.
    public func clearSession() {
        pollTask?.cancel()
        pollTask = nil
        tokenRefreshTask?.cancel()
        tokenRefreshTask = nil
        abandonRefreshInFlight()
        accessToken = nil
        sapisid = nil
        refreshToken = nil
        tokenExpiry = nil
        accountName = nil
        accountAvatarURL = nil
        resetChannels()
        isSignedIn = false
        pendingActivation = nil
    }

    /// Clears EVERYTHING (in-memory + keychain + cookies). Used by the test
    /// setup path that needs to drive a fresh device-code sign-in (the
    /// simulator's stale `__Secure-YT_TVFAS` from an earlier sign-in
    /// wasn't being honored by YouTube's player-config check — see
    /// TOSPlayerIOSUITests' skip message for the full root cause).
    public func clearAllForTest() {
        clearSession()
        clearKeychain()
        // Wipe both cookie stores (URLSession's binarycookies + WKWebView's
        // origin index). Without this, the IFrame would still see stale
        // cookies from the previous sign-in.
        if let cookies = HTTPCookieStorage.shared.cookies {
            for cookie in cookies {
                HTTPCookieStorage.shared.deleteCookie(cookie)
            }
        }
        // WKWebsiteDataStore is only available where WebKit ships (iOS, macOS,
        // visionOS, iPadOS). tvOS has no WebKit framework at all, so skip the
        // WKWebView-side cookie wipe there — the URLSession/HTTPCookieStorage
        // wipe above is the only one that exists.
        #if canImport(WebKit)
        let dataStore = WKWebsiteDataStore.default()
        dataStore.removeData(ofTypes: [WKWebsiteDataTypeCookies], modifiedSince: Date(timeIntervalSince1970: 0)) {
            authLog.notice("[clearAllForTest] WKWebsiteDataStore cookies removed")
        }
        authLog.notice("[clearAllForTest] cleared in-memory + keychain + HTTPCookieStorage + WKWebsiteDataStore")
        #else
        authLog.notice(
            "[clearAllForTest] cleared in-memory + keychain + HTTPCookieStorage (no WebKit on this platform)")
        #endif
    }

    /// Returns a valid access token, refreshing if necessary.
    public func validAccessToken() async throws -> String {
        if let t = accessToken, let exp = tokenExpiry, exp > Date() { return t }
        return try await refreshedAccessToken()
    }

    private func abandonRefreshInFlight() {
        sessionGeneration += 1
        refreshInFlight?.cancel()
        refreshInFlight = nil
    }

    // MARK: - Proactive token refresh

    /// Schedules a background Task that sleeps until `AuthTuning.refreshLeadTime` before expiry, then
    /// refreshes. After a failed refresh it tries again every `AuthTuning.refreshRetryDelay`.
    func scheduleProactiveRefresh() {
        tokenRefreshTask?.cancel()
        guard let expiry = tokenExpiry, refreshToken != nil else { return }
        let delay = max(expiry.timeIntervalSinceNow - AuthTuning.refreshLeadTime, 0)
        authLog.notice("scheduleProactiveRefresh() — refreshing in \(Int(delay))s")
        let sleep = dependencies.sleep
        tokenRefreshTask = Task { [weak self] in
            var nextDelay = delay
            while true {
                try? await sleep(nextDelay)
                guard !Task.isCancelled, let self, self.isSignedIn else { return }
                do {
                    _ = try await self.refreshedAccessToken()
                    authLog.notice("scheduleProactiveRefresh() — token refreshed ✅")
                    return
                } catch {
                    authLog.error("scheduleProactiveRefresh() failed: \(String(describing: error))")
                    nextDelay = AuthTuning.refreshRetryDelay
                }
            }
        }
    }
}

import FirebaseCore
import FirebaseCrashlytics
import NonstopIOS
import NonstopIOSCore
import SwiftUI

/// tvOS entry point for Nonstop.
/// The device-code + QR sign-in flow is natively designed for Apple TV —
/// the user reads a code on screen and activates on their phone at yt.be/activate.
@main
struct NonstopTVApp: App {
    // Declared without default values so that init() can call FirebaseApp.configure()
    // before any of these objects are instantiated.
    @State private var api: InnerTubeAPI
    @State private var authService: AuthService
    @State private var browseViewModel: BrowseViewModel
    @State private var settingsStore: SettingsStore
    /// Shared download service — required by RootView and VideoCardView even on
    /// tvOS (where downloads are disabled in UI). Must be present in the environment
    /// or SwiftUI throws a fatal "No Observable object of type VideoDownloadService"
    /// error at launch.
    #if ENABLE_DOWNLOADS
    @State private var cardDownloadService: VideoDownloadService
    #endif

    init() {
        // #92: see AppEntry.swift's init() for why order matters here — settingsStore
        // must exist before deciding whether to configure Firebase at all.
        let settingsStore = SettingsStore()
        CrashlyticsLogger.isEnabled = !settingsStore.settings.disableAnalytics
        if CrashlyticsLogger.isEnabled {
            FirebaseApp.configure()
        }
        let poTokenProvider: (any PoTokenProvider)? = {
            if let url = settingsStore.settings.poTokenServiceURL {
                return ServerPoTokenProvider(serviceURL: url)
            }
            return BotGuardClient()
        }()
        let api = InnerTubeAPI(authToken: nil, poTokenProvider: poTokenProvider)
        _api = State(initialValue: api)
        _authService = State(initialValue: AuthService())
        _browseViewModel = State(initialValue: BrowseViewModel(api: api))
        _settingsStore = State(initialValue: settingsStore)
        #if ENABLE_DOWNLOADS
        _cardDownloadService = State(initialValue: VideoDownloadService(api: api))
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .appServices(
                    api: api, authService: authService, browseViewModel: browseViewModel, settingsStore: settingsStore
                )
                #if ENABLE_DOWNLOADS
            .environment(cardDownloadService)
                #endif
        }
    }
}

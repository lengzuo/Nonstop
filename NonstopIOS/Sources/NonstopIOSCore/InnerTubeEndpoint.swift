import Foundation

/// One InnerTube request: where it goes, as which client, and with which sign-in.
struct InnerTubeEndpoint {
    enum Host {
        case youTube
        case googleAPIs
    }

    enum Key {
        case web
        case androidVR
    }

    enum Auth {
        case none
        case bearer(String)
        /// Sent again with a new token after HTTP 401. A nil token sends no sign-in.
        case renewable(String?)
        /// www.youtube.com accepts a Bearer token only together with `X-Goog-AuthUser`.
        case webBearer(String)
        case sapisid(String)

        var label: String {
            switch self {
            case .none, .renewable(nil): "none"
            case .bearer, .renewable, .webBearer: "Bearer"
            case .sapisid: "SAPISIDHASH"
            }
        }
    }

    struct Client {
        let label: String
        let nameID: String
        let version: String
        var userAgent: String?
    }

    let path: String
    var host = Host.youTube
    let client: Client
    var key: Key? = .web
    var isCompact = false
    var auth = Auth.none
    var visitorData: String?
    var timeout: TimeInterval?
}

extension InnerTubeEndpoint.Client {
    static let iOS = Self(
        label: "iOS", nameID: InnerTubeClients.iOS.nameID, version: InnerTubeClients.iOS.version,
        userAgent: InnerTubeClients.iOS.userAgent)
    static let android = Self(
        label: "Android", nameID: InnerTubeClients.Android.nameID, version: InnerTubeClients.Android.version,
        userAgent: InnerTubeClients.Android.userAgent)
    static let androidVR = Self(
        label: "AndroidVR", nameID: InnerTubeClients.AndroidVR.nameID, version: InnerTubeClients.AndroidVR.version,
        userAgent: InnerTubeClients.AndroidVR.userAgent)
    static let visionOS = Self(
        label: "VisionOS", nameID: InnerTubeClients.VisionOS.nameID, version: InnerTubeClients.VisionOS.version,
        userAgent: InnerTubeClients.VisionOS.userAgent)
    static let web = Self(
        label: "WEB", nameID: InnerTubeClients.Web.nameID, version: InnerTubeClients.Web.version)
    static let webChrome = Self(
        label: "WebAuth", nameID: InnerTubeClients.Web.nameID, version: InnerTubeClients.Web.version,
        userAgent: InnerTubeClients.Web.userAgent)
    static let webCreator = Self(
        label: "WebCreator", nameID: InnerTubeClients.WebCreator.nameID,
        version: InnerTubeClients.WebCreator.version, userAgent: InnerTubeClients.WebCreator.userAgent)
    static let webEmbedded = Self(
        label: "TVEmbedded", nameID: InnerTubeClients.TVEmbedded.nameID,
        version: InnerTubeClients.TVEmbedded.version, userAgent: InnerTubeClients.Web.userAgent)
    static let mobileWeb = Self(
        label: "MWEB", nameID: InnerTubeClients.MWEB.nameID, version: InnerTubeClients.MWEB.version,
        userAgent: InnerTubeClients.MWEB.userAgent)
    static let webSafari = Self(
        label: "WebSafari", nameID: InnerTubeClients.WebSafari.nameID,
        version: InnerTubeClients.WebSafari.version, userAgent: InnerTubeClients.WebSafari.userAgent)
    static let tv = Self(label: "TV", nameID: InnerTubeClients.TV.nameID, version: InnerTubeClients.TV.version)
}

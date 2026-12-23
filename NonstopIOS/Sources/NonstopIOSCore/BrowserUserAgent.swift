import Foundation

/// User agents for requests and web views that are not an InnerTube client. InnerTube clients
/// keep theirs in `InnerTubeClients`.
package enum BrowserUserAgent {
    package static let safariOnMac = safariOnMac(version: "17.5")

    package static func safariOnMac(version: String) -> String {
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(version) Safari/605.1.15"
    }

    /// The TV player uses the cookies that the TV device-code sign-in sets.
    package static let tizenTV =
        "Mozilla/5.0 (SMART-TV; Linux; Tizen 5.0) AppleWebKit/537.36 (KHTML, like Gecko) SamsungBrowser/2.1 Chrome/56.0.2924.0 TV Safari/537.36"
}

package extension URLSession {
    /// For checks of stream URLs: no cookies and no shared cache. A new session for each request
    /// is never released, because nothing invalidates it.
    static let mediaProbe = URLSession(configuration: .ephemeral)
}

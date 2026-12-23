import NonstopIOSCore
import SwiftUI

/// Text with links for timestamps ("1:23" seeks) and, if asked, for URLs. It is a separate view so
/// that SwiftUI searches the text again only when the text changes.
struct LinkedText: View {
    private let text: String
    private let detectsURLs: Bool

    init(_ text: String, detectsURLs: Bool = false) {
        self.text = text
        self.detectsURLs = detectsURLs
    }

    var body: some View {
        Text(linkedText)
    }

    private var linkedText: AttributedString {
        var attributed = AttributedString(text)
        if detectsURLs {
            let matches = SharedParsers.links?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
            for match in matches {
                guard let url = match.url,
                    let range = Range(match.range, in: text).flatMap({ Range($0, in: attributed) })
                else { continue }
                attributed[range].link = url
            }
        }
        for (range, seconds) in findTimestamps(in: text) {
            guard let range = Range(range, in: attributed), attributed[range].link == nil else { continue }
            attributed[range].link = URL(string: "nonstop://seek/\(Int(seconds))")
        }
        return attributed
    }
}

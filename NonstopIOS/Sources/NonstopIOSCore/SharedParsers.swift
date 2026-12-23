import Foundation

/// A regular expression that is compiled once. Keep each pattern in a `static let`.
package struct TextPattern: Sendable {
    private let regex: NSRegularExpression

    package init(_ pattern: String, options: NSRegularExpression.Options = []) {
        do {
            regex = try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            preconditionFailure("Invalid pattern \(pattern): \(error)")
        }
    }

    /// The first group that is not empty.
    package func firstCapture(in text: String) -> String? {
        captures(in: text)?.first { !$0.isEmpty }
    }

    /// The groups of the first match. A group that did not match is an empty string.
    package func captures(in text: String) -> [String]? {
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { group in
            Range(match.range(at: group), in: text).map { String(text[$0]) } ?? ""
        }
    }

    package func ranges(in text: String) -> [Range<String.Index>] {
        regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
    }

    package func removingMatches(in text: String) -> String {
        regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
    }
}

package enum SharedParsers {
    package static let streamPrefix = TextPattern(#"^(Streamed|Premiered|Started)\s+"#)

    /// Reads "5/27/26, 4:00 PM".
    package static let scheduledDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "M/d/yy, h:mm a"
        return formatter
    }()

    package static let links = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
}

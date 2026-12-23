import Foundation

// MARK: - Text extraction helpers

extension InnerTubeAPI {

    func extractText(_ dict: [String: Any]) -> String? {
        if let simple = dict["simpleText"] as? String { return simple }
        if let runs = dict["runs"] as? [[String: Any]] {
            return runs.compactMap { $0["text"] as? String }.joined()
        }
        return nil
    }

    /// For collab videos YouTube renders the author line as multiple runs, e.g.
    /// [{"text":"Inequality Media", browseId:"UC_IM"}, {"text":" and "},
    ///  {"text":"Robert Reich", browseId:"UC_RBR"}].
    /// extractText() joins them all → "Inequality Media and Robert Reich".
    /// This helper returns only the run whose browseEndpoint.browseId matches
    /// `channelId`, falling back to the full extractText result when no run matches.
    func extractText(_ dict: [String: Any], matchingChannelId channelId: String) -> String? {
        guard let runs = dict["runs"] as? [[String: Any]] else {
            return extractText(dict)
        }
        for run in runs {
            guard let text = run["text"] as? String, !text.trimmingCharacters(in: .whitespaces).isEmpty else {
                continue
            }
            let browseId =
                ((run["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any])?["browseId"]
                as? String
            if browseId == channelId { return text }
        }
        return extractText(dict)
    }

    func parseDuration(_ text: String) -> TimeInterval? {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        switch parts.count {
        case 2: return TimeInterval(parts[0] * 60 + parts[1])
        case 3: return TimeInterval(parts[0] * 3600 + parts[1] * 60 + parts[2])
        default: return nil
        }
    }

    /// Extracts the display title from an itemSectionRenderer header dict.

    func extractSectionTitle(from header: [String: Any]) -> String? {
        let rendererKeys = [
            "tileGroupHeaderRenderer",
            "itemSectionHeaderRenderer",
            "richSectionHeaderRenderer",
            "sectionHeaderRenderer",
        ]
        for key in rendererKeys {
            if let renderer = header[key] as? [String: Any],
                let titleObj = renderer["title"] as? [String: Any],
                let text = extractText(titleObj)
            {
                return text
            }
        }
        return nil
    }

    /// Maps a section label ("Today", "Yesterday", …) to an approximate Date.
    func parseSectionDate(_ title: String) -> Date? {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: .now)
        switch title.lowercased() {
        case "today": return startOfToday
        case "yesterday": return calendar.date(byAdding: .day, value: -1, to: startOfToday)
        case "this week": return calendar.date(byAdding: .day, value: -4, to: startOfToday)
        case "last week": return calendar.date(byAdding: .day, value: -10, to: startOfToday)
        case "earlier this month": return calendar.date(byAdding: .day, value: -15, to: startOfToday)
        case "this month": return calendar.date(byAdding: .day, value: -7, to: startOfToday)
        case "last month": return calendar.date(byAdding: .month, value: -1, to: startOfToday)
        default: return parseRelativeDate(title)
        }
    }

    /// Parses "Scheduled for 5/27/26, 4:00 PM" style strings from upcoming video tiles.
    /// Returns the scheduled future date, or nil if the format is not recognised.
    func parseScheduledDate(_ text: String) -> Date? {
        guard let date = Patterns.scheduled.firstCapture(in: text) else { return nil }
        return SharedParsers.scheduledDate.date(from: date)
    }

    func parseRelativeDate(_ text: String) -> Date? {
        let stripped = SharedParsers.streamPrefix.removingMatches(in: text).lowercased()
        guard let captures = Patterns.relativeDate.captures(in: stripped),
            let value = Int(captures[0]),
            let unit = Patterns.secondsPerUnit[captures[1]]
        else { return nil }
        return Date(timeIntervalSinceNow: -TimeInterval(value) * unit)
    }

    func extractNumber(_ text: String) -> Int? {
        // Suffix path: extract leading decimal + K/M/B multiplier (e.g. "1.5K" → 1500)
        if let captures = Patterns.abbreviatedNumber.captures(in: text),
            let value = Double(captures[0].replacingOccurrences(of: ",", with: "")),
            let multiplier = Patterns.multipliers[captures[1].uppercased()]
        {
            return Int(value * multiplier)
        }
        // Plain path: strip non-digits (handles commas in "1,234 views")
        let digits = text.replacingOccurrences(of: ",", with: "")
            .components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
        return digits.isEmpty ? nil : Int(digits)
    }
}

private enum Patterns {
    static let scheduled = TextPattern(#"^Scheduled for\s+(.+)"#)
    static let relativeDate = TextPattern(#"(\d+)\s+(second|minute|hour|day|week|month|year)s?\s+ago"#)
    static let abbreviatedNumber = TextPattern(#"([\d,]+(?:\.\d+)?)\s*([KkMmBb])\b"#)
    // Look-behind and look-ahead: "12:345" must not give a 12:34 match.
    static let timestamp = TextPattern(#"(?<!\d)(\d{1,2}:\d{2}(?::\d{2})?)(?!\d)"#)

    static let multipliers: [String: Double] = ["K": 1_000, "M": 1_000_000, "B": 1_000_000_000]
    static let secondsPerUnit: [String: TimeInterval] = [
        "second": 1, "minute": 60, "hour": 3_600, "day": 86_400,
        "week": 7 * 86_400, "month": 30 * 86_400, "year": 365 * 86_400,
    ]
}

// MARK: - Timestamp detection (public, used by UI layer for linkification)

/// Finds all MM:SS and HH:MM:SS timestamp patterns in `text` and returns their
/// string ranges paired with the corresponding `TimeInterval` in seconds.
/// Used by `descriptionAttributedString` and `CommentRowView` to make timestamps tappable.
public func findTimestamps(in text: String) -> [(range: Range<String.Index>, seconds: TimeInterval)] {
    Patterns.timestamp.ranges(in: text).compactMap { range in
        let parts = text[range].split(separator: ":").compactMap { Int($0) }
        switch parts.count {
        case 2: return (range, TimeInterval(parts[0] * 60 + parts[1]))
        case 3: return (range, TimeInterval(parts[0] * 3600 + parts[1] * 60 + parts[2]))
        default: return nil
        }
    }
}

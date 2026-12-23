import Foundation

// MARK: - HLS Master Manifest Parser
//
// Parses an HLS master playlist (M3U8) and returns a map of stream height → variant URL.
// Extracted from PlaybackQualityManager.fetchHLSVariantURLs (task #133, SRP-1).
//
// On iOS/macOS the parser prefers the H.264 (avc1) variant when both HEVC and H.264
// are present at the same resolution. On tvOS the first-seen variant is kept as-is
// (tvOS hardware decoders handle HEVC efficiently with lower power consumption).

/// Parses `manifestText` as an HLS master playlist and returns a map of
/// stream height (e.g. 1080) → absolute variant playlist URL.
///
/// - Parameters:
///   - manifestText: The raw text content of the `.m3u8` master playlist.
///   - baseURL: Base URL used to resolve relative URIs in the manifest.
/// - Returns: Dictionary mapping height in pixels to the best variant URL for that height.
public func parseHLSMasterManifest(_ manifestText: String, baseURL: URL) -> [Int: URL] {
    var best: [Int: (url: URL, isH264: Bool)] = [:]
    for variant in HLSVariant.all(in: manifestText) {
        guard let height = variant.height, let url = variant.url(relativeTo: baseURL) else { continue }
        guard let current = best[height] else {
            best[height] = (url, variant.isH264)
            continue
        }
        #if !os(tvOS)
        if !current.isH264, variant.isH264 { best[height] = (url, true) }
        #endif
    }
    return best.mapValues(\.url)
}

/// Returns a map of stream height → variant URL for one dubbed-audio content ID.
/// A nil `contentID` returns the variants with the original audio.
public func parseHLSVariantURLsForLanguage(
    _ contentID: String?,
    from manifest: String,
    baseURL: URL
) -> [Int: URL] {
    let matching = HLSVariant.all(in: manifest).filter { variant in
        contentID.map(variant.hasAudioContentID) ?? !variant.hasAudioContentID
    }
    return urlsByHeight(matching, baseURL: baseURL, uniquingWith: { _, last in last })
}

/// Returns one variant URL for each height. The first one wins, because YouTube lists the
/// original audio before the dubbed audio.
public func parseHLSAllVariants(from manifest: String, baseURL: URL) -> [Int: URL] {
    urlsByHeight(HLSVariant.all(in: manifest), baseURL: baseURL, uniquingWith: { first, _ in first })
}

/// Returns the URL of the highest variant that is at least `minHeight` high.
public func parseHLSBestVariant(from manifest: String, baseURL: URL, minHeight: Int) -> URL? {
    parseHLSAllVariants(from: manifest, baseURL: baseURL)
        .filter { $0.key >= minHeight }
        .max { $0.key < $1.key }?
        .value
}

private func urlsByHeight(
    _ variants: [HLSVariant], baseURL: URL, uniquingWith combine: (URL, URL) -> URL
) -> [Int: URL] {
    let pairs = variants.compactMap { variant -> (Int, URL)? in
        guard let height = variant.height, height > 0, let url = variant.url(relativeTo: baseURL) else { return nil }
        return (height, url)
    }
    return Dictionary(pairs, uniquingKeysWith: combine)
}

/// Produces an AVFoundation-safe HLS master while preserving separate audio renditions.
/// YouTube's VisionOS master mixes H.264 and VP9 variants; tvOS may select an unsupported
/// VP9 entry even when resolution hints are set. Filtering the master (rather than loading
/// a video-only variant) keeps `EXT-X-MEDIA` audio groups and removes incompatible video.
public func filterHLSMasterManifest(
    _ manifest: String,
    maximumHeight: Int,
    requiredVideoCodec: String
) -> String {
    let lines = manifest.components(separatedBy: .newlines)
    var output: [String] = []
    var shouldDropNextURI = false

    for line in lines {
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        if shouldDropNextURI {
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("#EXT-X-STREAM-INF:") {
                shouldDropNextURI = false
            } else if trimmed.hasPrefix("#") {
                output.append(line)
                continue
            } else {
                shouldDropNextURI = false
                continue
            }
        }

        if trimmed.hasPrefix("#EXT-X-STREAM-INF:") {
            let height = HLSVariant.height(inTag: trimmed)
            let codecMatches = trimmed.localizedCaseInsensitiveContains(requiredVideoCodec)
            guard codecMatches, let height, height <= maximumHeight else {
                shouldDropNextURI = true
                continue
            }
            output.append(line)
            continue
        }

        if trimmed.hasPrefix("#EXT-X-MEDIA:"),
            trimmed.localizedCaseInsensitiveContains("TYPE=AUDIO"),
            hlsMediaLineIsOriginalAudio(trimmed)
        {
            if trimmed.contains("DEFAULT=NO") {
                output.append(line.replacingOccurrences(of: "DEFAULT=NO", with: "DEFAULT=YES"))
            } else if !trimmed.contains("DEFAULT=") {
                output.append(line + ",DEFAULT=YES")
            } else {
                output.append(line)
            }
            continue
        }

        output.append(line)
    }

    return output.joined(separator: "\n")
}

private func hlsMediaLineIsOriginalAudio(_ line: String) -> Bool {
    if line.localizedCaseInsensitiveContains("original")
        && !line.localizedCaseInsensitiveContains("dubbed")
    {
        return true
    }
    guard let encoded = extractQuotedHLSAttribute("YT-EXT-XTAGS", from: line) else {
        return false
    }
    let padded = encoded + String(repeating: "=", count: (4 - encoded.count % 4) % 4)
    guard let data = Data(base64Encoded: padded) else { return false }
    return data.range(of: Data("original".utf8)) != nil
        && data.range(of: Data("dubbed".utf8)) == nil
}

// MARK: - Audio rendition

/// Returns the URL of the audio-only media playlist that the highest-bandwidth variant
/// of the master playlist uses (`AUDIO="<group>"` → `#EXT-X-MEDIA:TYPE=AUDIO`), or nil
/// when the master has no separate audio playlist.
public func parseHLSBestAudioPlaylistURL(from manifest: String, baseURL: URL) -> URL? {
    let lines = manifest.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
    var audioURLByGroup: [String: URL] = [:]
    var bestGroup: (bandwidth: Int, group: String)?
    for line in lines {
        if line.hasPrefix("#EXT-X-MEDIA:"), HLSAttribute.type.value(in: line) == "AUDIO",
            let group = HLSAttribute.groupID.value(in: line), let uri = HLSAttribute.uri.value(in: line),
            let url = URL(string: uri, relativeTo: baseURL)?.absoluteURL
        {
            audioURLByGroup[group] = url
        } else if line.hasPrefix("#EXT-X-STREAM-INF:"), let group = HLSAttribute.audio.value(in: line) {
            let bandwidth = HLSAttribute.bandwidth.value(in: line).flatMap(Int.init) ?? 0
            if bandwidth > (bestGroup?.bandwidth ?? -1) { bestGroup = (bandwidth, group) }
        }
    }
    if let group = bestGroup?.group, let url = audioURLByGroup[group] { return url }
    return audioURLByGroup.values.first
}

private enum HLSAttribute: String, CaseIterable {
    case type = "TYPE"
    case groupID = "GROUP-ID"
    case uri = "URI"
    case audio = "AUDIO"
    case bandwidth = "BANDWIDTH"

    private static let patterns = Dictionary(
        uniqueKeysWithValues: allCases.map { ($0, TextPattern("[:,]" + $0.rawValue + #"=(?:"([^"]*)"|([^,]*))"#)) })

    func value(in line: String) -> String? {
        Self.patterns[self]?.firstCapture(in: line)
    }
}

import Foundation

/// One `#EXT-X-STREAM-INF` tag of an HLS master playlist and the URI that belongs to it.
struct HLSVariant {
    private static let resolution = TextPattern(#"RESOLUTION=\d+x(\d+)"#)
    private static let codecList = TextPattern(#"CODECS="([^"]*)""#)

    let tag: String
    let uri: String

    var height: Int? { Self.height(inTag: tag) }
    var isH264: Bool { Self.codecList.firstCapture(in: tag)?.contains("avc1") ?? false }
    var hasAudioContentID: Bool { tag.contains("YT-EXT-AUDIO-CONTENT-ID=") }

    func hasAudioContentID(_ id: String) -> Bool {
        tag.contains("YT-EXT-AUDIO-CONTENT-ID=\"\(id)\"") || tag.contains("YT-EXT-AUDIO-CONTENT-ID=\(id)")
    }

    func url(relativeTo base: URL) -> URL? {
        URL(string: uri, relativeTo: base)?.absoluteURL
    }

    static func height(inTag tag: String) -> Int? {
        resolution.firstCapture(in: tag).flatMap(Int.init)
    }

    /// RFC 8216 puts the URI directly after the stream tag. A comment can stand between them, but
    /// after another tag the URI can belong to that tag.
    static func all(in manifest: String) -> [HLSVariant] {
        var variants: [HLSVariant] = []
        var pendingTag: String?
        for line in manifest.split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-STREAM-INF") {
                pendingTag = line
            } else if line.hasPrefix("#EXT") {
                pendingTag = nil
            } else if !line.isEmpty, !line.hasPrefix("#"), let tag = pendingTag {
                variants.append(HLSVariant(tag: tag, uri: line))
                pendingTag = nil
            }
        }
        return variants
    }
}

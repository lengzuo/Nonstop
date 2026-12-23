/// Limits how many on-screen cards may prefetch at the same time. A card keeps its slot until
/// it leaves the screen, so a grid with many visible cards does not prefetch all of them.
struct VisiblePrefetchSlots {
    static let capacity = 4

    private var holders: Set<String> = []

    mutating func acquire(_ videoId: String) -> Bool {
        guard holders.count < Self.capacity else { return false }
        return holders.insert(videoId).inserted
    }

    mutating func release(_ videoId: String) {
        holders.remove(videoId)
    }
}

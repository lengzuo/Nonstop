import Foundation
import Observation

/// An unfinished video and the position where the user stopped.
public struct ContinueWatchingItem: Identifiable, Equatable, Sendable {
    public let video: Video
    public let position: TimeInterval
    /// 0.0 – 1.0
    public let watchedFraction: Double

    public var id: String { video.id }

    /// `VideoStateStore` keeps the fraction and not the duration, so the duration comes from both values.
    public var remaining: TimeInterval {
        guard watchedFraction > 0 else { return 0 }
        return max(0, position / watchedFraction - position)
    }

    /// For example "12 min" or "1 hr, 5 min". Never less than one minute.
    public var remainingText: String {
        Duration.seconds(max(60, remaining))
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
}

// MARK: - ContinueWatchingViewModel
//
// The "Continue Watching" row of the Home tab. `LocalWatchHistoryStore` gives the videos and
// their order, and `VideoStateStore` gives the positions. A finished video has no saved position,
// so it leaves the row. The row does not depend on the feed, so a feed refresh does not change it.

@MainActor
@Observable
public final class ContinueWatchingViewModel {

    public static let maxItems = 15

    private var positions: [String: VideoStateStore.State] = [:]

    private let history: LocalWatchHistoryStore
    private let states: VideoStateStore
    private let observers = NotificationObservers()

    public init(history: LocalWatchHistoryStore = .shared, states: VideoStateStore = .shared) {
        self.history = history
        self.states = states
        observers.observe(.videoStateDidChange) { [weak self] _ in
            Task { await self?.load() }
        }
        observers.onHideVideo { [weak self] videoId in
            Task { await self?.remove(videoId: videoId) }
        }
    }

    /// Most recently watched first.
    public var items: [ContinueWatchingItem] {
        let unfinished = history.entries.lazy.compactMap { [positions] entry -> ContinueWatchingItem? in
            let video = entry.video
            guard !video.isShort, !video.isLive, let state = positions[video.id] else { return nil }
            return ContinueWatchingItem(
                video: video, position: state.position, watchedFraction: state.watchedFraction)
        }
        return Array(unfinished.prefix(Self.maxItems))
    }

    public func load() async {
        positions = await states.allStates()
    }

    /// Forgets the saved position. The video stays in the watch history.
    public func remove(videoId: String) async {
        positions[videoId] = nil
        await states.clear(videoId: videoId)
    }
}

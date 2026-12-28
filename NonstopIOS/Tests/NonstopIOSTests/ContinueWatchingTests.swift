import Foundation
import Testing

@testable import NonstopIOSCore

@MainActor
@Suite("Continue Watching row")
struct ContinueWatchingTests {

    private let history: LocalWatchHistoryStore
    private let states = VideoStateStore(suiteName: "test-\(UUID().uuidString)")

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)"))
        history = LocalWatchHistoryStore(defaults: defaults)
    }

    private func watch(
        _ id: String, position: TimeInterval, duration: TimeInterval = 1_000, isLive: Bool = false,
        isShort: Bool = false
    ) async {
        history.record(Video(id: id, title: id, channelTitle: "Chan", isLive: isLive, isShort: isShort))
        await states.save(videoId: id, position: position, duration: duration)
    }

    private func loadedViewModel(daysLater: Double = 0) async -> ContinueWatchingViewModel {
        let vm = ContinueWatchingViewModel(
            history: history, states: states, now: { Date(timeIntervalSinceNow: daysLater * 24 * 60 * 60) })
        await vm.load()
        return vm
    }

    @Test("Shows unfinished videos, most recently watched first")
    func unfinishedMostRecentFirst() async {
        await watch("a", position: 100)
        await watch("b", position: 200)
        let vm = await loadedViewModel()
        #expect(vm.items.map(\.id) == ["b", "a"])
        #expect(vm.items.first?.position == 200)
    }

    @Test("Leaves out finished videos, videos that were only opened, Shorts and live streams")
    func leavesOutOtherVideos() async {
        await watch("finished", position: 960)
        await watch("opened", position: 3)
        await watch("short", position: 20, duration: 50, isShort: true)
        await watch("live", position: 100, isLive: true)
        #expect(await loadedViewModel().items.isEmpty)
    }

    @Test("A position without a history entry gives no card")
    func positionWithoutHistory() async {
        await states.save(videoId: "synced", position: 100, duration: 1_000)
        #expect(await loadedViewModel().items.isEmpty)
    }

    @Test("Shows at most maxItems videos")
    func capsItems() async {
        for index in 0..<(ContinueWatchingViewModel.maxItems + 3) { await watch("v\(index)", position: 100) }
        #expect(await loadedViewModel().items.count == ContinueWatchingViewModel.maxItems)
    }

    @Test("Shows a video for 30 days after the user last watched it")
    func showsRecentVideo() async {
        await watch("a", position: 100)
        #expect(await loadedViewModel(daysLater: 29).items.map(\.id) == ["a"])
    }

    @Test("After 30 days a video leaves the row and keeps its position and history entry")
    func hidesOldVideo() async {
        await watch("a", position: 100)
        #expect(await loadedViewModel(daysLater: 31).items.isEmpty)
        #expect(await states.state(for: "a")?.position == 100)
        #expect(history.videos.map(\.id) == ["a"])
    }

    @Test("Watching an old video again puts it back in the row")
    func watchingAgainShowsVideo() async throws {
        let old = VideoStateStore.State(position: 100, watchedFraction: 0.1, daysAgo: 40)
        let suite = "test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set(try JSONEncoder().encode(["a": old]), forKey: VideoStateStore.defaultsKey)
        let states = VideoStateStore(suiteName: suite)
        history.record(Video(id: "a", title: "a", channelTitle: "Chan"))
        let vm = ContinueWatchingViewModel(history: history, states: states)
        await vm.load()
        #expect(vm.items.isEmpty)
        await states.save(videoId: "a", position: 200, duration: 1_000)
        await vm.load()
        #expect(vm.items.map(\.id) == ["a"])
    }

    @Test("Remove forgets the position and keeps the history entry")
    func removeForgetsPosition() async {
        await watch("a", position: 100)
        let vm = await loadedViewModel()
        await vm.remove(videoId: "a")
        #expect(vm.items.isEmpty)
        #expect(await states.state(for: "a") == nil)
        #expect(history.videos.map(\.id) == ["a"])
    }

    @Test("Clearing the watch history empties the row without a reload")
    func clearHistoryEmptiesRow() async {
        await watch("a", position: 100)
        let vm = await loadedViewModel()
        history.clear()
        #expect(vm.items.isEmpty)
    }

    @Test("The remaining time comes from the position and the fraction")
    func remainingTime() async throws {
        await watch("a", position: 280, duration: 1_000)
        let item = try #require(await loadedViewModel().items.first)
        #expect(abs(item.remaining - 720) < 0.001)
        #expect(item.remainingText.contains("12"))
    }

    @Test("The remaining time is never shown as zero minutes")
    func remainingTimeMinimum() {
        let item = ContinueWatchingItem(
            video: Video(id: "a", title: "a", channelTitle: "Chan"), position: 90, watchedFraction: 0.9)
        #expect(item.remainingText.contains("1"))
        #expect(!item.remainingText.contains("0"))
    }

    @Test("Saving a position tells the row to update", .timeLimit(.minutes(1)))
    func savePostsChange() async {
        let observers = NotificationObservers()
        let states = states
        let (changes, continuation) = AsyncStream<Void>.makeStream()
        observers.observe(.videoStateDidChange) { _ in continuation.yield() }
        await states.save(videoId: "a", position: 100, duration: 1_000)
        var iterator = changes.makeAsyncIterator()
        #expect(await iterator.next() != nil)
    }
}

extension VideoStateStore.State {
    fileprivate init(position: TimeInterval, watchedFraction: Double, daysAgo: Double) {
        self.init(position: position, watchedFraction: watchedFraction)
        timestamp = Date(timeIntervalSinceNow: -daysAgo * 24 * 60 * 60)
    }
}

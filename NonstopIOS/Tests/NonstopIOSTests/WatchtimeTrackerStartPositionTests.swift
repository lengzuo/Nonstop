import Foundation
import Testing

@testable import NonstopIOSCore

// MARK: - WatchtimeTrackerStartPositionTests
//
// A video that opens at 0 instead of at its saved position must not lose that position. The
// tracker used to save the playhead before the player moved to the start position, which deleted
// the saved position (5 s or less counts as "not started") or replaced it with a few seconds.

private final class OfflineURLProtocol: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}

@MainActor
@Suite("WatchtimeTracker start position")
struct WatchtimeTrackerStartPositionTests {

    private static let saved: TimeInterval = 600
    private static let duration: TimeInterval = 1_200

    private let states = VideoStateStore(suiteName: "test-\(UUID().uuidString)")
    private let tracker: WatchtimeTracker

    init() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [OfflineURLProtocol.self]
        tracker = WatchtimeTracker(
            api: InnerTubeAPI(authToken: nil, session: URLSession(configuration: config)), states: states)
        await states.save(videoId: "video", position: Self.saved, duration: Self.duration)
        _ = tracker.transition(to: "video", cpn: "cpn", flushPosition: 0, flushDuration: 0, waitsForStart: true)
    }

    private func savedPosition() async -> TimeInterval? {
        await states.state(for: "video")?.position
    }

    @Test("The first tick at 0 does not delete the saved position")
    func firstTickKeepsPosition() async {
        await tracker.checkpointIfDue(position: 0.5, duration: Self.duration)
        #expect(await savedPosition() == Self.saved)
    }

    @Test("Closing before the start position is applied keeps the saved position")
    func closeKeepsPosition() async {
        await tracker.checkpoint(position: 8, duration: Self.duration)
        #expect(await savedPosition() == Self.saved)
    }

    @Test("Opening another video while this one loads keeps the saved position")
    func switchKeepsPosition() async {
        let flush = tracker.transition(
            to: "next", cpn: "cpn", flushPosition: 0, flushDuration: Self.duration)
        await flush()
        #expect(await savedPosition() == Self.saved)
    }

    @Test("Progress is saved after the start position is applied")
    func savesAfterStart() async {
        tracker.startApplied(videoId: "video")
        await tracker.checkpoint(position: 630, duration: Self.duration)
        await tracker.checkpoint(position: 660, duration: Self.duration)
        #expect(await savedPosition() == 660)
    }

    @Test("A late callback of the previous video does not start this session")
    func lateCallbackIsIgnored() async {
        tracker.startApplied(videoId: "previous")
        await tracker.checkpoint(position: 8, duration: Self.duration)
        #expect(await savedPosition() == Self.saved)
    }

    @Test("A new source for the current video holds progress until it is at the position")
    func newSourceHoldsProgress() async {
        tracker.startApplied(videoId: "video")
        tracker.waitForStart()
        await tracker.checkpoint(position: 1, duration: Self.duration)
        #expect(await savedPosition() == Self.saved)
    }

    @Test("Going back to the beginning still forgets the position")
    func rewindForgetsPosition() async {
        tracker.startApplied(videoId: "video")
        await tracker.recordSeek(to: 0, from: 601, duration: Self.duration)
        await tracker.checkpoint(position: 2, duration: Self.duration)
        #expect(await savedPosition() == nil)
    }
}

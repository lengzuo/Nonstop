import Foundation
import Testing

@testable import NonstopIOS
@testable import NonstopIOSCore

@MainActor
@Suite("Playback start position")
struct PlaybackStartPositionTests {

    private let vm = PlaybackViewModel()
    private let video = Video(id: "start-\(UUID().uuidString)", title: "Video", channelTitle: "Channel")

    init() {
        vm.currentVideo = video
    }

    private func save(_ position: TimeInterval) async {
        await VideoStateStore.shared.save(videoId: video.id, position: position, duration: 1_200)
    }

    private func forget() async {
        await VideoStateStore.shared.clear(videoId: video.id)
    }

    @Test("Uses the saved position")
    func savedPosition() async {
        await save(600)
        await vm.resolveStartPosition(for: video)
        #expect(vm.savedPositionToRestore == 600)
        await forget()
    }

    @Test("A requested time wins over the saved position and is used once")
    func requestedTimeWins() async {
        await save(600)
        vm.requestedStartTime = 90
        await vm.resolveStartPosition(for: video)
        #expect(vm.savedPositionToRestore == 90)
        #expect(vm.requestedStartTime == nil)
        await forget()
    }

    @Test("A video without a saved position starts at the beginning")
    func noSavedPosition() async {
        await vm.resolveStartPosition(for: video)
        #expect(vm.savedPositionToRestore == nil)
    }

    @Test("A load that was replaced does not take the requested time of the new one")
    func replacedLoadLeavesRequest() async {
        vm.requestedStartTime = 90
        await vm.resolveStartPosition(for: Video(id: "replaced", title: "Old", channelTitle: "Channel"))
        #expect(vm.savedPositionToRestore == nil)
        #expect(vm.requestedStartTime == 90)
    }

    @Test("A new source continues where the video was")
    func newSourceKeepsPosition() {
        vm.currentTime = 300
        vm.keepPositionForNewSource()
        #expect(vm.savedPositionToRestore == 300)
    }

    @Test("A new source keeps a start position that was not applied yet")
    func newSourceKeepsPendingStart() {
        vm.savedPositionToRestore = 600
        vm.currentTime = 0.5
        vm.keepPositionForNewSource()
        #expect(vm.savedPositionToRestore == 600)
    }

    @Test("A seek before the item is ready changes the start position")
    func seekWhileLoading() {
        vm.savedPositionToRestore = 600
        vm.seekRelative(seconds: 10)
        #expect(vm.savedPositionToRestore == 610)
    }

    #if !os(tvOS)
    @Test("The web player waits for its start position")
    func webPlayerWaitsForStart() async {
        await save(600)
        let web = TOSPlayerViewModel(videoId: video.id, api: InnerTubeAPI())
        await web.resolveStartPosition()
        #expect(web.startTime == 600)
        web.confirmStartPosition(at: 0.5, state: .buffering)
        #expect(web.isWaitingForStart)
        web.confirmStartPosition(at: 599.6, state: .playing)
        #expect(!web.isWaitingForStart)
        await forget()
    }
    #endif
}

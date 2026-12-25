import AVFoundation
import Foundation
import Observation
import Testing

@testable import NonstopIOS
@testable import NonstopIOSCore

@Suite("Player item lifecycle: stall restart and end of item", .serialized, .timeLimit(.minutes(1)))
@MainActor
struct PlayerItemLifecycleTests {

    enum Interruption: CaseIterable {
        case stop, suspend
    }

    @Test("A stalled player that is stopped or suspended stays silent", arguments: Interruption.allCases)
    func interruptedPlayerStaysSilentAfterStall(interruption: Interruption) async throws {
        let vm = PlaybackViewModel()
        try await startPlaying(vm, seconds: 30)
        let recovery = try await stall(vm)

        switch interruption {
        case .stop: vm.stop()
        case .suspend: vm.suspend()
        }
        await recovery.value

        #expect(vm.player.rate == 0)
        #expect(!vm.isPlaying)
    }

    @Test("A stalled player that nobody stops starts again")
    func stalledPlayerRecovers() async throws {
        let vm = PlaybackViewModel()
        try await startPlaying(vm, seconds: 30)
        let recovery = try await stall(vm)

        await recovery.value

        #expect(vm.player.rate > 0)
        #expect(vm.isPlaying)
        vm.stop()
    }

    @Test("The end of an item runs the end-of-video flow, whichever path set the item")
    func endOfItemEndsVideo() async throws {
        let vm = viewModelWithoutNextVideo()
        try await startPlaying(vm, seconds: 0.5)

        await waitUntil { vm.videoEnded }

        #expect(vm.videoEnded)
    }

    @Test("The end of an item in a different player is ignored")
    func endOfForeignItemIsIgnored() async throws {
        let vm = viewModelWithoutNextVideo()
        try await startPlaying(vm, seconds: 30)
        let foreignItem = AVPlayerItem(url: try silentAudioFile(seconds: 1))

        await postEnd(of: foreignItem)
        #expect(!vm.videoEnded)

        await postEnd(of: try #require(vm.player.currentItem))
        #expect(vm.videoEnded)
        vm.stop()
    }

    private func viewModelWithoutNextVideo() -> PlaybackViewModel {
        let vm = PlaybackViewModel()
        vm.settings.loopEnabled = false
        vm.settings.shuffleEnabled = false
        vm.settings.autoplayEnabled = false
        return vm
    }

    private func startPlaying(_ vm: PlaybackViewModel, seconds: Double) async throws {
        let item = AVPlayerItem(url: try silentAudioFile(seconds: seconds))
        vm.player.replaceCurrentItem(with: item)
        for await status in item.statusStream where status != .unknown { break }
        try #require(item.status == .readyToPlay)
        vm.player.rate = 1
        vm.isPlaying = true
    }

    private func stall(_ vm: PlaybackViewModel) async throws -> Task<Void, Never> {
        vm.player.pause()
        await waitUntil { !vm.isPlaying }
        return try #require(vm.stallRecoveryTask)
    }

    private func postEnd(of item: AVPlayerItem) async {
        NotificationCenter.default.post(name: AVPlayerItem.didPlayToEndTimeNotification, object: item)
        await Task { @MainActor in }.value
    }

    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
        while !condition() {
            await withCheckedContinuation { continuation in
                withObservationTracking {
                    _ = condition()
                } onChange: {
                    Task { @MainActor in continuation.resume() }
                }
            }
        }
    }

    private func silentAudioFile(seconds: Double) throws -> URL {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
        let frames = AVAudioFrameCount(seconds * format.sampleRate)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).caf")
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
        return url
    }
}

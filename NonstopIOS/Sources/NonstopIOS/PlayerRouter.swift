#if os(iOS)
import Foundation
import OSLog
import NonstopIOSCore

private let routerLog = Logger(subsystem: appSubsystem, category: "PlayerRouter")

// MARK: - PlayerRouter
//
// Single "open this video" decision point for iOS. Every place that lets the user
// tap a video calls `open(video:api:)`, so the engine choice (`PlayerEngine.choose`)
// and the mini-player conflict rule live in one place. AVPlayer and TOS playback are
// mutually exclusive: opening one stops the other first.
//
// The engine is chosen once, when the video opens (ADR-0010). When AVPlayer fails, or
// has no ready item within `PlaybackTuning.avPlayerStartBudget`, before any item of the
// load became ready, the router reopens the same video in TOS. That is a load-time
// choice, not the mid-playback handoff ADR-0007 forbids.
@MainActor
@Observable
public final class PlayerRouter {
    private let playerState: PlayerStateStore
    private let tosState: TOSPlayerStateStore
    private let settingsStore: SettingsStore
    private var lastAPI: InnerTubeAPI?
    private var avPlayerFallbackMarks = AVPlayerFallbackMarks()

    public init(playerState: PlayerStateStore, tosState: TOSPlayerStateStore, settingsStore: SettingsStore) {
        self.playerState = playerState
        self.tosState = tosState
        self.settingsStore = settingsStore
        playerState.vm.onLoadFailure = { [weak self] video, failure in
            Task { @MainActor [weak self] in self?.reopenInTOS(video: video, after: failure) }
        }
    }

    /// `incognito` (#94) skips recording this video to watch history / resume
    /// position — currently only honored by the TOS pipeline.
    public func open(video: Video, api: InnerTubeAPI, incognito: Bool = false, startTime: TimeInterval? = nil) {
        lastAPI = api
        let engine = engine(for: video)
        routerLog.notice(
            "[router] open id=\(video.id, privacy: .public) engine=\(String(describing: engine), privacy: .public)")
        switch engine {
        case .tos:
            if playerState.presentation != .hidden { playerState.stop() }
            tosState.play(video: video, api: api, incognito: incognito)
        case .avPlayer:
            if tosState.presentation != .hidden { tosState.stop() }
            playerState.vm.updateSettings(settingsStore.settings)
            playerState.play(video: video, startTime: startTime)
            playerState.vm.watchStartBudget()
        }
    }

    public func engine(for video: Video) -> PlayerEngine {
        PlayerEngine.choose(engineInputs(for: video))
    }

    /// Turns audio-only on and reopens the TOS player's current video, which then
    /// plays on AVPlayer from the current TOS position.
    func reopenCurrentTOSVideoAsAudioOnly(api: InnerTubeAPI) {
        guard let video = tosState.currentVideo else { return }
        let position = tosState.vm?.currentTime
        tosState.vm?.saveProgress()
        settingsStore.settings.audioOnlyMode = true
        open(video: video, api: api, startTime: position)
    }

    func engineInputs(for video: Video) -> PlayerEngine.Inputs {
        PlayerEngine.Inputs(
            useTOSPlayerOnIOS: settingsStore.useTOSPlayerOnIOS,
            backgroundPlaybackEnabled: settingsStore.settings.backgroundPlaybackEnabled,
            audioOnlyMode: settingsStore.settings.audioOnlyMode,
            isTOSFallbackVideo: tosState.fallbackVideoId == video.id,
            isAVPlayerFallbackVideo: avPlayerFallbackMarks.contains(video.id)
        )
    }

    private func reopenInTOS(video: Video, after failure: AVPlayerLoadFailure) {
        let attempt = AVPlayerFallbackMarks.Attempt(
            videoId: video.id,
            isStillOpen: playerState.presentation != .hidden && playerState.vm.currentVideoId == video.id,
            itemBecameReady: playerState.vm.didBecomeReady,
            tosAvailable: settingsStore.useTOSPlayerOnIOS && lastAPI != nil
        )
        guard let api = lastAPI, avPlayerFallbackMarks.handOverToTOS(after: attempt) else { return }
        routerLog.notice(
            "[router] AVPlayer could not start \(video.id, privacy: .public) (\(String(describing: failure), privacy: .public)) — reopening in TOS"
        )
        open(video: video, api: api)
        if settingsStore.settings.audioOnlyMode {
            tosState.vm?.noticeMessage = String(
                localized: "Audio only is not available for this video", bundle: .module)
        }
    }
}
#endif  // os(iOS)

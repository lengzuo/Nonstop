import AVFoundation
import NonstopIOSCore
import os

#if canImport(UIKit)
import UIKit
#endif

private let audioOnlyLog = CrashlyticsLogger(category: "AudioOnly")

// MARK: - Audio-Only Playback Mode
//
// In audio-only mode an audio-only stream is the first and only AVPlayerItem:
// no HLS video item is loaded, and PlayerStateStore keeps the AVPlayerLayer empty.
// When no audio-only stream plays, the normal item plays with the layer still empty
// and a toast says so. TOS opens only when AVPlayer cannot play the video (ADR-0010).

extension PlaybackViewModel {

    private struct AudioSource {
        let label: String
        let userAgent: String
        let resolve: () async throws -> (info: PlayerInfo, audioURL: URL?)
    }

    /// Switches the current video between audio-only and video, and reloads it at the
    /// current position on the item that fits the new mode.
    /// The caller is responsible for persisting `store.settings.audioOnlyMode`.
    @MainActor
    func toggleAudioOnlyLive() {
        isAudioOnlyMode.toggle()
        settings.audioOnlyMode = isAudioOnlyMode
        toastMessage =
            isAudioOnlyMode
            ? String(localized: "Audio-Only Mode", bundle: .module)
            : String(localized: "Video Mode", bundle: .module)
        guard let video = currentVideo else { return }
        let position = currentTime
        audioOnlyLog.notice(
            "[audioOnly] live toggle → audioOnly=\(self.isAudioOnlyMode) — reloading \(video.id) at \(Int(position))s")
        load(video: video, startTime: position > 0 ? position : nil)
    }

    /// Loads the adaptive audio stream of `video` as the only item. Returns `false`
    /// when no client returns an audio stream that AVPlayer accepts.
    func loadAudioOnlyFirst(video: Video, cached: CachedVideoData) async -> Bool {
        let start = await audioOnlyStartTime(for: video)
        for source in audioSources(for: video, cached: cached) {
            guard currentVideo?.id == video.id, !Task.isCancelled else { return true }
            let resolved: (info: PlayerInfo, audioURL: URL?)
            do {
                resolved = try await source.resolve()
            } catch {
                audioOnlyLog.notice("[audioOnly] \(source.label) request failed: \(error)")
                continue
            }
            let info = resolved.info
            guard !info.video.isLive, let url = resolved.audioURL else {
                audioOnlyLog.notice("[audioOnly] \(source.label) has no audio-only stream")
                continue
            }
            guard currentVideo?.id == video.id else { return true }
            playerInfo = info
            duration = info.video.duration ?? 0
            availableCaptions = info.captionTracks
            autoApplyCaptionPreference(tracks: info.captionTracks)
            if await tryLoadAudioURL(url, userAgent: source.userAgent, for: video, seekTo: start) {
                audioOnlyLog.notice(
                    "[audioOnly] loaded audio-only item first via \(source.label) — no HLS video item for \(video.id)")
                return true
            }
        }
        return false
    }

    func announceNoAudioOnlySource(for video: Video) {
        audioOnlyLog.notice(
            "[audioOnly] no audio-only stream for \(video.id) — playing the normal item with the layer detached")
        toastMessage = String(localized: "Audio only is not available for this video", bundle: .module)
    }

    func startAudioOnlySession(
        video: Video,
        cached: CachedVideoData,
        cachedTrackingURLs: PlaybackTrackingURLs?,
        authTrackingTask: Task<PlaybackTrackingURLs?, Never>?
    ) {
        #if canImport(UIKit)
        setupRemoteCommandCenter()
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            audioOnlyLog.error("[audioOnly] AVAudioSession setActive(true) failed: \(error.localizedDescription)")
        }
        UIApplication.shared.isIdleTimerDisabled = true
        updateNowPlayingInfo()
        #endif
        guard let info = playerInfo else { return }
        phase2Task = Task(priority: .utility) { [weak self] in
            await self?.loadAsyncPhase2(
                video: video,
                cached: cached,
                info: info,
                cachedTrackingURLs: cachedTrackingURLs,
                authTrackingTask: authTrackingTask,
                sponsorCached: false
            )
        }
    }

    private func audioSources(for video: Video, cached: CachedVideoData) -> [AudioSource] {
        let api = self.api
        let videoId = video.id
        return [
            AudioSource(label: "visionOS HLS audio playlist", userAgent: InnerTubeClients.VisionOS.userAgent) {
                let info = try await api.fetchPlayerInfoVisionOS(videoId: videoId)
                guard let manifestURL = info.hlsURL else { return (info, nil) }
                let audioURL = await Self.audioPlaylistURL(
                    manifestURL: manifestURL, userAgent: InnerTubeClients.VisionOS.userAgent)
                return (info, audioURL)
            },
            AudioSource(label: "iOS adaptive", userAgent: InnerTubeClients.iOS.userAgent) {
                let info: PlayerInfo
                if let cachedInfo = cached.playerInfo {
                    info = cachedInfo
                } else {
                    info = try await api.fetchPlayerInfo(videoId: videoId)
                }
                return (info, info.bestAdaptiveAudioURL)
            },
            AudioSource(label: "android_vr adaptive", userAgent: InnerTubeClients.AndroidVR.userAgent) {
                let info = try await api.fetchPlayerInfoAndroidVR(videoId: videoId)
                return (info, info.bestAdaptiveAudioURL)
            },
        ]
    }

    private static func audioPlaylistURL(manifestURL: URL, userAgent: String) async -> URL? {
        var request = URLRequest(url: manifestURL)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
            let text = String(data: data, encoding: .utf8)
        else { return nil }
        return parseHLSBestAudioPlaylistURL(from: text, baseURL: manifestURL)
    }

    private func audioOnlyStartTime(for video: Video) async -> TimeInterval {
        if let start = requestedStartTime, start > 0 {
            requestedStartTime = nil
            return start
        }
        let saved = await VideoStateStore.shared.state(for: video.id)?.position ?? 0
        return saved > 5 ? saved : 0
    }

    /// Builds an `AVURLAsset` for the audio URL, checks playability, and makes it the
    /// current item. Returns `true` once the item is installed.
    private func tryLoadAudioURL(
        _ url: URL, userAgent: String, for video: Video, seekTo seekTime: TimeInterval
    ) async -> Bool {
        let opts: [String: Any] = [
            "AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": userAgent]
        ]
        let asset = AVURLAsset(url: url, options: opts)
        guard (try? await asset.load(.isPlayable)) == true else { return false }
        guard currentVideo?.id == video.id, !Task.isCancelled else { return true }

        let item = AVPlayerItem(asset: asset)
        item.audioTimePitchAlgorithm = .spectral

        // BUG-009: replace the current item BEFORE setting up the observer.
        audioOnlyItemActive = true
        player.replaceCurrentItem(with: item)
        itemObserverTask?.cancel()
        itemObserverTask = Task { [weak self] in
            for await status in item.statusStream {
                guard let self, !Task.isCancelled else { return }
                switch status {
                case .readyToPlay:
                    self.markItemReady()
                    audioOnlyLog.notice(
                        "[benchmark] readyToPlay — audio-only — videoId=\(video.id) title=\(video.title)")
                    audioOnlyLog.notice("✅ Audio-only AVPlayerItem readyToPlay")
                    if seekTime > 0 { self.seek(to: seekTime) }
                    self.player.rate = Float(self.settings.playbackSpeed)
                    self.isPlaying = true
                    self.loadAudioTracks(from: item)
                    self.isLoading = false
                case .failed:
                    let err = item.error.map { "\($0)" } ?? "nil"
                    audioOnlyLog.error("❌ Audio-only AVPlayerItem failed: \(err)")
                    self.audioOnlyItemActive = false
                    self.error = item.error
                case .unknown:
                    audioOnlyLog.notice("Audio-only: AVPlayerItem status unknown (loading)")
                @unknown default:
                    break
                }
            }
        }

        audioOnlyLog.notice("Audio-only: loaded \(url.absoluteString.prefix(80))")
        return true
    }
}

import AVFoundation
import NonstopIOSCore

private let playerLog = CrashlyticsLogger(category: "Player")

/// Why the AVPlayer path could not start a video.
public enum AVPlayerLoadFailure: Equatable, Sendable {
    case noPlayableStream
    case startTimedOut
}

extension PlaybackViewModel {

    /// Records that the current load produced a ready item. From then on no failure of
    /// this load hands the video to TOS (ADR-0007).
    func markItemReady() {
        guard !didBecomeReady else { return }
        didBecomeReady = true
    }

    func reportLoadFailureIfNothingPlayed(_ failure: AVPlayerLoadFailure = .noPlayableStream) {
        guard !didBecomeReady, let video = currentVideo, let onLoadFailure else { return }
        playerLog.notice("[loadFailure] \(String(describing: failure)) for \(video.id) — handing back to router")
        onLoadFailure(video, failure)
    }

    /// Belongs to the current load: the next `load(video:)` and `stop()` cancel it.
    func watchStartBudget(_ budget: Duration = PlaybackTuning.avPlayerStartBudget) {
        startBudgetTask?.cancel()
        startBudgetTask = Task { [weak self] in
            try? await Task.sleep(for: budget)
            guard !Task.isCancelled else { return }
            self?.reportLoadFailureIfNothingPlayed(.startTimedOut)
        }
    }

    func cancelStartBudget() {
        startBudgetTask?.cancel()
        startBudgetTask = nil
    }
}

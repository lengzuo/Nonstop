import AVFoundation
import NonstopIOSCore

private let playerLog = AppLogger(category: "Player")

// MARK: - Start position
//
// Where the video starts has one owner. `resolveStartPosition` reads it before the first source
// is tried, and `applyStartPosition` uses it for the source that becomes ready, whichever that is.
// The tracker saves no progress in between: the playhead is still at 0 then, and saving it would
// replace the position to resume from.

extension PlaybackViewModel {

    /// A requested time (a link, a mode change, a retry) wins over the position in watch history.
    func resolveStartPosition(for video: Video) async {
        // A cancelled load must not take the requested time of the load that replaced it.
        guard currentVideo?.id == video.id, !Task.isCancelled else { return }
        let requested = requestedStartTime
        requestedStartTime = nil
        if let requested, requested > 0 {
            savedPositionToRestore = requested
            playerLog.notice("Starting at requested position \(Int(requested))s for \(video.id)")
            return
        }
        let saved = await VideoStateStore.shared.state(for: video.id)?.position
        guard let saved, currentVideo?.id == video.id, !Task.isCancelled else { return }
        savedPositionToRestore = saved
        playerLog.notice("Restoring position \(Int(saved))s for \(video.id)")
    }

    /// Moves the ready item to the start position, then lets the tracker save progress.
    func applyStartPosition() {
        guard let video = currentVideo else { return }
        guard let position = savedPositionToRestore, position > 0, let item = player.currentItem else {
            savedPositionToRestore = nil
            tracker.startApplied(videoId: video.id)
            return
        }
        savedPositionToRestore = nil
        currentTime = position
        let itemID = ObjectIdentifier(item)
        player.seek(
            to: CMTime(seconds: position, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                // A replaced item brings its own start position.
                guard let self, let current = self.player.currentItem, ObjectIdentifier(current) == itemID
                else { return }
                self.tracker.startApplied(videoId: video.id)
            }
        }
    }

    /// Call before a playing video continues on a new source, so that it does not start again at 0.
    func keepPositionForNewSource() {
        let position = savedPositionToRestore ?? currentTime
        guard position > 0 else { return }
        savedPositionToRestore = position
        tracker.waitForStart()
    }
}

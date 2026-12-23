#if !os(tvOS)
import Foundation
import NonstopIOSCore
import os

private let tosLog = Logger(subsystem: appSubsystem, category: "TOSPlayer")

extension TOSPlayerViewModel: EmbedSponsorBlockPlayer {
    static let sponsorSkipSignal = "tosplayer.sponsorskip"

    func skipManually(_ segment: SponsorSegment) {
        seekTo(segment.end)
        manuallySkippedSegment = segment
        currentToastSegment = nil
    }

    // MARK: - Undo auto-skip (#20)
    //
    // The `.skip` case above already sets `activeSkipEnd = seg.end`, which is exactly
    // the flag `SponsorBlockDecisionEngine.decide` checks via `isSkipInProgress` to
    // avoid re-triggering a skip on a segment already in flight. Seeking back into the
    // segment via undo therefore does NOT need to touch `activeSkipEnd` at all — time
    // is once again `< activeSkipEnd`, so `isSkipInProgress` stays true and the engine
    // won't re-skip until playback naturally reaches the segment's end again (at which
    // point `checkSponsorSkip`'s own `time >= end` check clears the flag, by when
    // there's no longer a matching segment at the current time to skip).
    func didAutoSkip(_ segment: SponsorSegment) {
        recentAutoSkip = segment
        undoAutoSkipDismissTask?.cancel()
        undoAutoSkipDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            guard let self, self.recentAutoSkip?.start == segment.start else { return }
            self.recentAutoSkip = nil
        }
    }

    /// Seeks back to the start of the most recently auto-skipped segment and dismisses
    /// the "Skipped — Undo" toast. See this section's header comment for why this is
    /// safe from an immediate re-skip.
    func undoAutoSkip() {
        guard let segment = recentAutoSkip else { return }
        tosLog.notice(
            "[SponsorBlock] undo AUTO-SKIP category=\(segment.category.rawValue) — seeking back to \(segment.start, format: .fixed(precision: 2))s"
        )
        undoAutoSkipDismissTask?.cancel()
        recentAutoSkip = nil
        seekTo(segment.start)
    }

    /// Reports a segment as incorrect to SponsorBlock (#67). Returns `false` without a
    /// network call for segments with no `apiUUID` (e.g. UI-test-injected synthetic
    /// segments, which don't exist on SponsorBlock's servers to vote on).
    func reportIncorrectSegment(_ segment: SponsorSegment) async -> Bool {
        guard let uuid = segment.apiUUID else {
            tosLog.notice(
                "[SponsorBlock] report-incorrect skipped — no apiUUID for category=\(segment.category.rawValue) segment=[\(segment.start, format: .fixed(precision: 1))s–\(segment.end, format: .fixed(precision: 1))s]"
            )
            return false
        }
        let ok = await sponsorService.reportIncorrect(uuid: uuid)
        tosLog.notice(
            "[SponsorBlock] report-incorrect \(ok ? "SUCCEEDED" : "FAILED") category=\(segment.category.rawValue) uuid=\(uuid, privacy: .private)"
        )
        return ok
    }
}
#endif

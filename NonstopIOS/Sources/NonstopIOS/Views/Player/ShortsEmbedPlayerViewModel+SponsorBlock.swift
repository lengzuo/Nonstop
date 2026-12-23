#if !os(tvOS)
import NonstopIOSCore

extension ShortsEmbedPlayerViewModel: EmbedSponsorBlockPlayer {
    static let sponsorSkipSignal = "shortsplayer.sponsorskip"

    func didAutoSkip(_ segment: SponsorSegment) {}
}
#endif

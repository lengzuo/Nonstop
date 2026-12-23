import Foundation
import Testing

@testable import NonstopIOSCore

@Suite("Section feed")
struct SectionFeedTests {

    private func video(
        _ id: String, isShort: Bool = false, isLive: Bool = false, isUpcoming: Bool = false,
        progress: Double? = nil, channel: String = "a"
    ) -> Video {
        var video = Video(
            id: id, title: id, channelTitle: "Channel \(channel)", channelId: channel, isLive: isLive,
            isUpcoming: isUpcoming, isShort: isShort)
        video.watchProgress = progress
        return video
    }

    private func feed(
        _ groups: [VideoGroup], section: BrowseSection.SectionType = .subscriptions, channelId: String? = nil,
        recommendedShorts: [Video] = [], configure: (inout AppSettings) -> Void = { _ in }
    ) -> SectionFeed {
        var settings = AppSettings()
        settings.hideShorts = false
        settings.hideLiveShorts = false
        settings.hideVideoPremieres = false
        settings.hideWatchedVideos = false
        configure(&settings)
        return SectionFeed(
            groups: groups, recommendedShorts: recommendedShorts, section: section,
            filter: .section(section, settings: settings, channelId: channelId))
    }

    @Test("Shorts go to the pinned row and other videos to the grid")
    func splitsShortsFromGrid() {
        let result = feed([VideoGroup(videos: [video("v1"), video("s1", isShort: true), video("v2")])])
        #expect(result.gridVideos.map(\.id) == ["v1", "v2"])
        #expect(result.pinnedShorts.map(\.id) == ["s1"])
        #expect(result.videoCount == 3)
        #expect(result.shortsCount == 1)
        #expect(result.regularCount == 2)
    }

    @Test("The Shorts section shows Shorts in the grid and pins none")
    func shortsSection() {
        let result = feed([VideoGroup(videos: [video("s1", isShort: true)])], section: .shorts)
        #expect(result.gridVideos.map(\.id) == ["s1"])
        #expect(result.pinnedShorts.isEmpty)
    }

    @Test("Recommended pins its own Shorts, not those of the groups")
    func recommendedPinsFetchedShorts() {
        let result = feed(
            [VideoGroup(videos: [video("s1", isShort: true)])], section: .recommended,
            recommendedShorts: [video("r1", isShort: true)])
        #expect(result.pinnedShorts.map(\.id) == ["r1"])
    }

    @Test("Each hide setting removes its videos from the grid and the shelves")
    func hideSettings() {
        let videos = [
            video("plain"), video("premiere", isUpcoming: true), video("watched", progress: 1),
            video("short", isShort: true),
        ]
        let result = feed([VideoGroup(videos: videos), VideoGroup(videos: videos, layout: .row)]) {
            $0.hideShorts = true
            $0.hideVideoPremieres = true
            $0.hideWatchedVideos = true
        }
        #expect(result.gridVideos.map(\.id) == ["plain"])
        #expect(result.rowGroups.map { $0.videos.map(\.id) } == [["plain"]])
        #expect(result.pinnedShorts.isEmpty)
    }

    @Test("History shows watched videos when the setting hides them elsewhere")
    func historyShowsWatched() {
        let result = feed([VideoGroup(videos: [video("watched", progress: 1)])], section: .history) {
            $0.hideWatchedVideos = true
        }
        #expect(result.gridVideos.map(\.id) == ["watched"])
    }

    @Test("The channel filter keeps all channels in the menu, and the last raw video starts the next page")
    func channelFilter() {
        let result = feed(
            [VideoGroup(videos: [video("b1", channel: "b"), video("a1"), video("s1", isShort: true, channel: "b")])],
            channelId: "a")
        #expect(result.gridVideos.map(\.id) == ["a1"])
        #expect(result.channels.map(\.id) == ["a", "b"])
        #expect(result.paginationTrigger?.id == "s1")
    }
}

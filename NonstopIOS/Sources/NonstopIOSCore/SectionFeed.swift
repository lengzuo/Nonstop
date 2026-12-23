import Foundation

/// What a section shows, computed from its video groups in one pass.
public struct SectionFeed: Sendable {
    public struct ChannelOption: Identifiable, Equatable, Sendable {
        public let id: String
        public let title: String
    }

    /// Horizontal shelves, in feed order.
    public private(set) var rowGroups: [VideoGroup] = []
    public private(set) var gridVideos: [Video] = []
    /// Shorts for the row above the grid. Empty for the Shorts section, which is all Shorts.
    public private(set) var pinnedShorts: [Video] = []
    /// The channels with a loaded video, sorted by title. Only Subscriptions has them (#62).
    public private(set) var channels: [ChannelOption] = []
    public private(set) var videoCount = 0
    public private(set) var shortsCount = 0
    /// The unfiltered last video, because `loadMoreIfNeeded` looks for it in the last group.
    public let paginationTrigger: Video?

    public var regularCount: Int { videoCount - shortsCount }

    init(
        groups: [VideoGroup], recommendedShorts: [Video], section: BrowseSection.SectionType, filter: FeedFilter
    ) {
        paginationTrigger = groups.last?.videos.last
        let isShortsSection = section == .shorts
        let isPinningGroupShorts = !isShortsSection && !filter.hidesShorts && section != .recommended
        var titlesByChannel: [String: String] = [:]

        for group in groups {
            var visible: [Video] = []
            for video in group.videos {
                videoCount += 1
                if video.isShort { shortsCount += 1 }
                if isPinningGroupShorts, video.isShort, !(filter.hidesLiveShorts && video.isLive) {
                    pinnedShorts.append(video)
                }
                if section == .subscriptions, let id = video.channelId, titlesByChannel[id] == nil {
                    titlesByChannel[id] = video.channelTitle
                }
                guard filter.allows(video) else { continue }
                if group.layout == .row {
                    visible.append(video)
                } else if isShortsSection || !video.isShort {
                    gridVideos.append(video)
                }
            }
            if group.layout == .row {
                var row = group
                row.videos = visible
                rowGroups.append(row)
            }
        }

        if section == .recommended, !filter.hidesShorts {
            pinnedShorts = recommendedShorts.filter { !(filter.hidesLiveShorts && $0.isLive && $0.isShort) }
        }
        channels =
            titlesByChannel
            .map { ChannelOption(id: $0.key, title: $0.value) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }
}

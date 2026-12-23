import Foundation

/// The user's "hide" settings as one test for each video, so that a list needs one pass.
public struct FeedFilter: Equatable, Sendable {
    var hidesShorts = false
    var hidesLiveShorts = false
    var hidesPremieres = false
    var hidesMostRelevant = false
    var watchedThreshold: Double?
    var channelId: String?

    public static let showAll = FeedFilter()

    public static func shortsSetting(_ settings: AppSettings) -> FeedFilter {
        FeedFilter(hidesShorts: settings.hideShorts)
    }

    public static func mostRelevantSetting(_ settings: AppSettings) -> FeedFilter {
        FeedFilter(hidesMostRelevant: settings.hideMostRelevantSection)
    }

    public static func searchResults(_ settings: AppSettings) -> FeedFilter {
        FeedFilter(
            hidesShorts: settings.hideShorts,
            hidesLiveShorts: settings.hideLiveShorts,
            hidesPremieres: settings.hideVideoPremieres)
    }

    /// History shows Shorts and watched videos whatever the settings are (#121). The channel
    /// filter and the Most Relevant setting apply only to Subscriptions (#62).
    public static func section(
        _ section: BrowseSection.SectionType, settings: AppSettings, channelId: String?
    ) -> FeedFilter {
        let isHistory = section == .history
        let isSubscriptions = section == .subscriptions
        return FeedFilter(
            hidesShorts: settings.hideShorts && !isHistory,
            hidesLiveShorts: settings.hideLiveShorts,
            hidesPremieres: settings.hideVideoPremieres,
            hidesMostRelevant: settings.hideMostRelevantSection && isSubscriptions,
            watchedThreshold: settings.hideWatchedVideos && !isHistory ? settings.hideWatchedThreshold : nil,
            channelId: isSubscriptions ? channelId : nil)
    }

    public func allows(_ video: Video) -> Bool {
        if hidesShorts, video.isShort { return false }
        if hidesLiveShorts, video.isLive, video.isShort { return false }
        if hidesPremieres, video.isUpcoming { return false }
        if hidesMostRelevant, video.isMostRelevant { return false }
        if let watchedThreshold, video.isWatched(threshold: watchedThreshold) { return false }
        if let channelId, video.channelId != channelId { return false }
        return true
    }

    public func apply(to videos: [Video]) -> [Video] {
        videos.filter(allows)
    }
}

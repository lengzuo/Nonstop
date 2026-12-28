import Foundation

enum AccessibilityID {
    enum Feed {
        static let loadingMore = "feed.loadingMore"
        static let noMoreVideos = "feed.noMoreVideos"
        static let loadMoreFailed = "feed.loadMoreFailed"
        static let retryLoadMore = "feed.retryLoadMore"
        static let subscribeHint = "feed.subscribeHint"
        static let currentQueueRow = "home.currentQueueRow"
        static let continueWatchingRow = "feed.continueWatchingRow"
        static func continueWatchingCard(_ videoId: String) -> String { "feed.continueWatchingCard.\(videoId)" }
    }

    enum WatchPage {
        static let list = "watchPage.list"
        static let noRelatedLabel = "watchPage.noRelatedLabel"
        static let loadMoreIndicator = "watchPage.loadMoreIndicator"
        static let titleButton = "watchPage.titleButton"
        static let channelButton = "watchPage.channelButton"
        static let likeButton = "watchPage.likeButton"
        static let dislikeButton = "watchPage.dislikeButton"
        static let shareButton = "watchPage.shareButton"
        static let saveButton = "watchPage.saveButton"
        static let descriptionDoneButton = "watchPage.descriptionDoneButton"
        static let progressBar = "watchPage.progressBar"

        static func row(videoId: String) -> String { "watchPage.row.\(videoId)" }
    }

    struct PlayerStrip {
        let back: String
        let previous: String
        let seekBack: String
        let seekForward: String
        let next: String
        let more: String
        let fullScreen: String

        static let tos = PlayerStrip(
            back: "tosPlayer.backButton", previous: "tosPlayer.previousButton",
            seekBack: "tosPlayer.seekBackButton", seekForward: "tosPlayer.seekForwardButton",
            next: "tosPlayer.nextButton", more: "tosPlayer.moreButton",
            fullScreen: "tosPlayer.fullScreenButton")

        static let standard = PlayerStrip(
            back: "player.backButton", previous: "player.prevBtn",
            seekBack: "player.seekBackButton", seekForward: "player.seekForwardButton",
            next: "player.nextBtn", more: "player.moreButton",
            fullScreen: "player.fullScreenButton")
    }

    enum Player {
        static let exitFullScreenButton = "player.exitFullScreenButton"
        static let panelCloseButton = "player.panelCloseButton"
        static let titleLabel = "player.titleLabel"
        static let channelName = "player.channelName"
        static let pipButton = "player.pipButton"
        static let airPlayButton = "player.airPlayButton"
        static let videoSurface = "player.videoSurface"
        static let morePanel = "player.moreMenu.panel"
        static let speedPicker = "player.speedPicker"
        static let qualityPicker = "player.qualityPicker"
        static let sleepTimerPicker = "player.sleepTimerPicker"
        static let captionPicker = "player.captionPicker"
        static let captionCue = "player.captionCue"
        static let captionStylePanel = "player.captionStylePanel"
        static let audioTrackPicker = "player.audioTrackPicker"
        static let captionPickerOff = "player.captionPicker.off"
        static let audioTrackPickerAuto = "player.audioTrackPicker.auto"
        static let descriptionSheet = "player.descriptionSheet"
        static let commentsSheet = "player.commentsSheet"
        static let moreMenuShareRow = "player.moreMenu.shareRow"

        static func captionTextSize(_ size: String) -> String { "player.captionStyle.textSize.\(size)" }
        static func captionBackground(_ background: String) -> String { "player.captionStyle.background.\(background)" }
        static func captionPickerTrack(id: some CustomStringConvertible) -> String {
            "player.captionPicker.track.\(id)"
        }
        static func audioTrackPickerTrack(id: some CustomStringConvertible) -> String {
            "player.audioTrackPicker.track.\(id)"
        }
    }

    enum TOSPlayer {
        static let speedButton = "tosPlayer.speedButton"
        static let exitFullScreenButton = "tosPlayer.exitFullScreenButton"
        static let undoAutoSkipToast = "tosPlayer.undoAutoSkipToast"
        static let reportSegmentButton = "tosPlayer.reportSegmentButton"
        static let videoSurface = "tosPlayer.videoSurface"
        static let skipToast = "tosPlayer.skipToast"
        static let brightnessHUD = "tosPlayer.brightnessHUD"
        static let volumeHUD = "tosPlayer.volumeHUD"
        static let commentsOverlay = "tosPlayer.commentsOverlay"
        static let chaptersOverlay = "tosPlayer.chaptersOverlay"

        static func chapterRow(id: UUID) -> String { "tosPlayer.chaptersOverlay.chapter.\(id)" }
    }

    enum TOSMoreMenu {
        static let panel = "tosPlayer.moreMenu.panel"
        static let likeRow = "tosPlayer.moreMenu.likeRow"
        static let dislikeRow = "tosPlayer.moreMenu.dislikeRow"
        static let speedRow = "tosPlayer.moreMenu.speedRow"
        static let shareRow = "tosPlayer.moreMenu.shareRow"
        static let commentsRow = "tosPlayer.moreMenu.commentsRow"
        static let chaptersRow = "tosPlayer.moreMenu.chaptersRow"
        static let loopRow = "tosPlayer.moreMenu.loopRow"
        static let sleepTimerRow = "tosPlayer.moreMenu.sleepTimerRow"
        static let audioOnlyRow = "tosPlayer.moreMenu.audioOnlyRow"

        static func speedOption(_ speed: Double) -> String { "tosPlayer.speedPanel.\(speed)" }
        static func sleepTimerOption(_ minutes: Int?) -> String {
            "tosPlayer.sleepTimerPanel.\(minutes.map(String.init) ?? "off")"
        }
    }

    enum Transcript {
        static let button = "player.transcriptButton"
        static let moreMenuRow = "player.moreMenu.transcriptRow"
        static let panel = "player.transcript.panel"
        static let closeButton = "player.transcript.closeButton"
        static let followButton = "player.transcript.followButton"

        static func row(_ index: Int) -> String { "player.transcript.row.\(index)" }
    }

    enum Settings {
        static let audioOnlyToggle = "settings.audioOnlyToggle"
    }
}

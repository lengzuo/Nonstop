import Foundation
import Observation
import os

private let homeLog = ViewModelLogger(category: "Home")

// MARK: - HomeViewModel
//
// The Home tab shows one feed: the videos of the subscribed channels.
// An account with no subscription videos gets the recommended feed in its place,
// and an empty recommended feed gets a "popular" search.

@MainActor
@Observable
public final class HomeViewModel {

    public enum FeedSource: Sendable {
        case subscriptions
        case recommended
        case popular
    }

    // MARK: - State

    public private(set) var videos: [Video] = [] {
        didSet {
            homeRegularVideos = videos.filter { !$0.isShort }
            updateHomeShorts()
        }
    }
    /// `nil` until the first page arrives, and when no source gave a video.
    public private(set) var source: FeedSource?
    public private(set) var isLoading: Bool = true
    public private(set) var didFailLoadingMore: Bool = false
    /// Shorts fetched explicitly via a search (the TV feeds give few of them).
    public private(set) var shortsVideos: [Video] = [] {
        didSet { updateHomeShorts() }
    }
    private var shortsNextPageToken: String? = nil
    private var isLoadingMoreShorts: Bool = false
    /// Background cascade started after `load()` finishes; keeps paging Shorts
    /// content toward `preloadMoreShorts`'s threshold. Cancelled on the next `load()`.
    private var shortsPreloadTask: Task<Void, Never>? = nil
    public private(set) var isRefreshing: Bool = false
    /// Timestamp of the last successful load. Used for staleness checks.
    public private(set) var loadedAt: Date? = nil

    private var pager = FeedPager()

    /// Non-Short videos for the main grid (Shorts are shown separately).
    public private(set) var homeRegularVideos: [Video] = []

    /// Short videos for the dedicated Shorts row: the search results, then the Shorts of the feed.
    public private(set) var homeShortsVideos: [Video] = []

    private func updateHomeShorts() {
        var seen = Set<String>()
        homeShortsVideos = (shortsVideos + videos.filter(\.isShort)).filter { seen.insert($0.id).inserted }
    }

    /// The feed is a substitute, so the view tells the user how to get their own feed.
    public var showsSubscribeHint: Bool { source == .recommended || source == .popular }

    // MARK: - Dependencies

    private let api: any InnerTubeAPIProtocol
    private let localSubscriptions: @Sendable () async -> [Video]
    private var loadTask: Task<Void, Never>?
    private var loadMoreTask: Task<Void, Never>?
    private static let maxPagesPerScroll = 5
    private static let popularQuery = "popular"
    private let observers = NotificationObservers()
    /// Tracks whether a non-nil auth token has been set. Used to distinguish a
    /// sign-in event (nil → non-nil) from a token refresh (non-nil → new non-nil)
    /// so that token refreshes during video playback do not trigger a feed reload.
    private var hasAuthToken: Bool = false

    public init(
        api: any InnerTubeAPIProtocol = InnerTubeAPI(),
        localSubscriptions: (@Sendable () async -> [Video])? = nil
    ) {
        self.api = api
        self.localSubscriptions =
            localSubscriptions ?? { await LocalSubscriptionFeedService.shared.fetchFeed(api: api) }
        observeNotifications()
    }

    // MARK: - Feed hide handling

    private func observeNotifications() {
        observers.onHideVideo { [weak self] in self?.removeVideo(id: $0) }
        observers.onHideChannel { [weak self] in self?.removeChannel(id: $0) }
        observers.onActiveChannelChange { [weak self] in
            guard let self, self.hasAuthToken else { return }
            self.load()
        }
    }

    public func removeVideo(id: String) {
        videos.removeAll { $0.id == id }
    }

    public func removeChannel(id: String) {
        videos.removeAll { $0.channelId == id }
    }

    /// Cancels all in-flight and background work (the main load task, the
    /// Shorts preload loop, and the feed-hide notification observers). Callers
    /// that create short-lived `HomeViewModel` instances — e.g. tests — should
    /// call this when done to avoid orphaned tasks bleeding state into later use.
    public func cancel() {
        loadTask?.cancel()
        shortsPreloadTask?.cancel()
        cancelPaging()
    }

    // MARK: - Public API

    public func load() {
        loadTask?.cancel()
        shortsPreloadTask?.cancel()
        cancelPaging()
        loadedAt = nil
        isRefreshing = true
        isLoading = true
        didFailLoadingMore = false
        videos = []
        shortsVideos = []
        shortsNextPageToken = nil
        source = nil
        pager = FeedPager()

        let isSignedIn = hasAuthToken
        loadTask = Task {
            async let firstPage = HomeViewModel.fetchFirstPage(
                api: api, isSignedIn: isSignedIn, localSubscriptions: localSubscriptions)
            async let signedInShorts: ([Video], String?)? =
                isSignedIn ? await HomeViewModel.fetchShortsVideos(api: api) : nil

            let first = await firstPage
            guard !Task.isCancelled else { return }
            if let first {
                source = first.source
                var seen = Set<String>()
                videos = first.page.videos.filter { seen.insert($0.id).inserted }
                pager = FeedPager(firstPage: first.page)
            }
            isLoading = false

            var shorts = await signedInShorts
            if shorts == nil, first != nil {
                shorts = await HomeViewModel.fetchShortsVideos(api: api)
            }
            guard !Task.isCancelled else { return }
            shortsVideos = shorts?.0 ?? []
            shortsNextPageToken = shorts?.1
            // Fill the initial threshold (6 iOS / 8 tvOS) quickly.
            // Further pages are loaded lazily as the user scrolls to the last card.
            await loadMoreShortsIfNeeded()
            isRefreshing = false
            loadedAt = Date()
            homeLog.notice(
                "load complete: source=\(String(describing: self.source)) videos=\(self.videos.count) regular=\(self.homeRegularVideos.count) shorts=\(self.homeShortsVideos.count) hasMore=\(self.hasMorePages)"
            )
            // Keep paging Shorts content in the background toward preloadMoreShorts's
            // higher threshold, without delaying the load completion above.
            shortsPreloadTask = Task { @MainActor [weak self] in
                await self?.preloadMoreShorts()
            }
        }
    }

    public func updateAuthToken(_ token: String?) async {
        let wasAuthenticated = hasAuthToken
        hasAuthToken = token != nil
        await api.setAuthToken(token)
        // A token refresh during playback keeps the sign-in state and must not reload the feed.
        let signInStateChanged = hasAuthToken != wasAuthenticated
        let neverLoaded = loadedAt == nil && !isRefreshing
        if signInStateChanged || neverLoaded {
            load()
        }
    }

    /// Refreshes the feed if the last successful load was more than
    /// `threshold` seconds ago (default 15 min). No-op while loading.
    public func refreshIfStale(threshold: TimeInterval = 15 * 60) {
        guard !isRefreshing else { return }
        let age = loadedAt.map { Date().timeIntervalSince($0) } ?? .infinity
        guard age > threshold else { return }
        let ageDesc = age.isFinite ? "\(Int(age))s" : "never loaded"
        homeLog.notice("refreshIfStale: age=\(ageDesc) — reloading")
        load()
    }

    // MARK: - Pagination

    public var isLoadingMore: Bool { loadMoreTask != nil }

    public var hasMorePages: Bool { pager.nextToken != nil }

    public func loadMore() {
        guard loadMoreTask == nil, !isLoading, let source, pager.nextToken != nil else { return }
        didFailLoadingMore = false
        loadMoreTask = Task {
            await loadPagesUntilGridGrows(from: source)
            guard !Task.isCancelled else { return }
            loadMoreTask = nil
        }
    }

    /// The view asks again only when its last card changes, so one call must add a card if it can.
    /// A failed request keeps the token, so "Try again" asks for the same page.
    private func loadPagesUntilGridGrows(from source: FeedSource) async {
        let initialCount = homeRegularVideos.count
        for _ in 0..<Self.maxPagesPerScroll {
            guard let token = pager.nextToken else { return }
            let page = await HomeViewModel.fetchNextPage(of: source, token: token, api: api)
            guard !Task.isCancelled else { return }
            guard let page else {
                didFailLoadingMore = true
                return
            }
            pager.advance(sent: token, page: page)
            append(page.videos)
            if homeRegularVideos.count > initialCount { return }
        }
    }

    /// Appends without sorting: a reorder would move cards under the user's scroll position.
    private func append(_ pageVideos: [Video]) {
        var seen = Set(videos.map(\.id))
        videos.append(contentsOf: pageVideos.filter { seen.insert($0.id).inserted })
    }

    private func cancelPaging() {
        loadMoreTask?.cancel()
        loadMoreTask = nil
    }

    /// Called by the view when the user scrolls to the last card in the Shorts row.
    /// Loads the next page unconditionally — no minimum-count threshold — so the row
    /// grows on demand as the user scrolls past the already-loaded cards.
    public func loadNextShortsPage() {
        guard !isLoadingMoreShorts, shortsNextPageToken != nil else { return }
        Task { @MainActor [weak self] in
            await self?.fetchAndAppendNextShortsPage()
        }
    }

    private func fetchAndAppendNextShortsPage() async {
        guard !isLoadingMoreShorts, shortsNextPageToken != nil else { return }
        isLoadingMoreShorts = true
        defer { isLoadingMoreShorts = false }
        _ = await fetchOneShortsPage()
    }

    /// Fetches one search-continuation page of Shorts. The Shorts row never uses the
    /// pages of the video grid: that made one scroll of the row move the grid's feed.
    /// Returns `true` if any new videos were appended.
    private func fetchOneShortsPage() async -> Bool {
        guard let token = shortsNextPageToken else { return false }
        do {
            let more = try await api.fetchShortsMore(continuationToken: token)
            let existingIDs = Set(shortsVideos.map(\.id))
            let newVideos = more.videos.filter { !existingIDs.contains($0.id) }
            shortsVideos.append(contentsOf: newVideos)
            shortsNextPageToken = more.nextPageToken
            homeLog.notice(
                "fetchOneShortsPage: added \(newVideos.count) total=\(shortsVideos.count) hasMore=\(more.nextPageToken != nil)"
            )
            return !newVideos.isEmpty
        } catch {
            homeLog.error("fetchOneShortsPage: failed: \(error.localizedDescription)")
            shortsNextPageToken = nil
            return false
        }
    }

    /// Auto-loads more Shorts search pages if the current count falls below
    /// the threshold needed to fill 2 horizontal screens.
    /// iOS: ~3 cards/screen → threshold = 6; tvOS: ~4 cards/screen → threshold = 8.
    func loadMoreShortsIfNeeded() async {
        #if os(tvOS)
        let threshold = 8
        #else
        let threshold = 6
        #endif
        guard !isLoadingMoreShorts else { return }
        isLoadingMoreShorts = true
        defer { isLoadingMoreShorts = false }
        while shortsVideos.count < threshold, shortsNextPageToken != nil {
            guard await fetchOneShortsPage() else { break }
        }
    }

    /// Continues fetching Shorts search pages in the background until
    /// `homeShortsVideos.count` reaches `preloadHighThreshold` or the search has no more
    /// pages. Started as a fire-and-forget task after `load()` finishes its fast initial
    /// fill (`loadMoreShortsIfNeeded`), so the Shorts row keeps growing without delaying
    /// `isRefreshing = false`.
    private func preloadMoreShorts() async {
        #if os(tvOS)
        let preloadHighThreshold = 50
        #else
        let preloadHighThreshold = 40
        #endif
        guard !isLoadingMoreShorts else { return }
        isLoadingMoreShorts = true
        defer { isLoadingMoreShorts = false }
        while !Task.isCancelled, homeShortsVideos.count < preloadHighThreshold, shortsNextPageToken != nil {
            guard await fetchOneShortsPage() else { break }
        }
    }

    // MARK: - Private fetch helpers

    /// Non-isolated so it runs concurrently with the feed request.
    private static func fetchShortsVideos(api: any InnerTubeAPIProtocol) async -> ([Video], String?) {
        do {
            let group = try await api.fetchShorts()
            let hasToken = group.nextPageToken != nil
            homeLog.notice("fetchShortsVideos → \(group.videos.count) shorts hasToken=\(hasToken)")
            return (group.videos, group.nextPageToken)
        } catch {
            homeLog.error("fetchShortsVideos failed: \(error.localizedDescription)")
            return ([], nil)
        }
    }

    /// Signed in: the first source that has a video for the grid, in the order
    /// subscriptions, recommended, popular. Signed out: the locally followed channels only.
    private static func fetchFirstPage(
        api: any InnerTubeAPIProtocol,
        isSignedIn: Bool,
        localSubscriptions: @Sendable () async -> [Video]
    ) async -> (source: FeedSource, page: VideoGroup)? {
        guard isSignedIn else {
            let local = await localSubscriptions()
            return local.isEmpty ? nil : (.subscriptions, VideoGroup(title: "Subscriptions", videos: local))
        }
        for source in [FeedSource.subscriptions, .recommended, .popular] {
            do {
                let page = try await fetchPage(of: source, token: nil, api: api)
                homeLog.notice("fetchFirstPage \(String(describing: source)): videos=\(page.videos.count)")
                if page.videos.contains(where: { !$0.isShort }) { return (source, page) }
            } catch {
                homeLog.error("fetchFirstPage \(String(describing: source)): \(error.localizedDescription)")
            }
        }
        return nil
    }

    private static func fetchNextPage(
        of source: FeedSource, token: String, api: any InnerTubeAPIProtocol
    ) async -> VideoGroup? {
        do {
            return try await retryWithBackoff(label: "HomeVM.\(String(describing: source))") {
                try await fetchPage(of: source, token: token, api: api)
            }
        } catch {
            homeLog.error("fetchNextPage \(String(describing: source)): \(error.localizedDescription)")
            return nil
        }
    }

    private static func fetchPage(
        of source: FeedSource, token: String?, api: any InnerTubeAPIProtocol
    ) async throws -> VideoGroup {
        switch source {
        case .subscriptions:
            try await api.fetchSubscriptions(continuationToken: token)
        case .recommended:
            try await api.fetchHome(continuationToken: token)
        case .popular:
            try await api.search(query: popularQuery, continuationToken: token, filter: .default)
        }
    }
}

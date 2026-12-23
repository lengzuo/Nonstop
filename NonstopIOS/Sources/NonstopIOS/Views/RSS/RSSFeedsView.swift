import NonstopIOSCore
import SwiftUI

// MARK: - RSSFeedsView

/// Shows videos from all active user-added RSS feed subscriptions.
/// Mimics the queue/playlist layout (compact card list, newest-first).

struct RSSFeedsView: View {
    @Environment(SettingsStore.self) private var store
    @LazyState private var vm = RSSFeedsViewModel()
    @State private var showAddFeed = false
    @State private var showManageFeeds = false

    #if os(iOS)
    @Environment(PlayerRouter.self) private var playerRouter
    #else
    @State private var selectedVideo: Video?
    #endif
    @Environment(\.innerTubeAPI) private var api

    var body: some View {
        VStack(spacing: 0) {
            #if os(iOS)
            // Inline header — shown because LibraryView hides the navigation bar globally.
            HStack {
                Text("RSS Feeds")
                    .font(AppTheme.Typography.h4)
                    .foregroundStyle(AppTheme.Palette.text)
                Spacer()
                Button {
                    showManageFeeds = true
                } label: {
                    Image(systemName: "list.bullet.indent")
                        .foregroundStyle(AppTheme.Palette.text)
                        .frame(
                            minWidth: AppTheme.Layout.minimumTouchTarget, minHeight: AppTheme.Layout.minimumTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Manage RSS Feeds")
                .accessibilityIdentifier("rss.manageFeedsButton")
                Button {
                    showAddFeed = true
                } label: {
                    Image(systemName: "plus")
                        .foregroundStyle(AppTheme.Palette.text)
                        .frame(
                            minWidth: AppTheme.Layout.minimumTouchTarget, minHeight: AppTheme.Layout.minimumTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Add RSS Feed")
                .accessibilityIdentifier("rss.addFeedButton")
            }
            .padding(.horizontal, AppTheme.Layout.pageMargin)
            NightShiftDivider()
            #endif

            Group {
                if vm.isLoading && vm.videos.isEmpty {
                    ProgressView()
                        .tint(AppTheme.Palette.accent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if vm.videos.isEmpty {
                    emptyState
                } else {
                    videoList
                }
            }
        }
        .nightShiftPage()
        .sheet(isPresented: $showAddFeed, onDismiss: { vm.load() }) {
            AddRSSFeedView()
        }
        .sheet(isPresented: $showManageFeeds, onDismiss: { vm.load() }) {
            ManageRSSFeedsView()
        }
        #if os(tvOS)
        .navigationDestination(item: $selectedVideo) { video in
            PlayerView(video: video, api: api)
        }
        #endif
        .task {
            vm.load()
        }
        .refreshable {
            vm.load()
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        NightShiftEmptyStateView(
            symbol: "dot.radiowaves.left.and.right",
            title: "No RSS Feeds",
            subtitle: "Add a YouTube channel RSS feed to see videos here.",
            actionTitle: "Add RSS Feed",
            actionIdentifier: "rss.emptyAddFeedButton"
        ) { showAddFeed = true }
    }

    // MARK: - Video List

    private var videoList: some View {
        let hideShorts = store.settings.hideShorts
        let hideLiveShorts = store.settings.hideLiveShorts
        let hideVideoPremieres = store.settings.hideVideoPremieres
        let displayVideos = vm.videos
            .filter { !hideShorts || !$0.isShort }
            .filter { !hideLiveShorts || !($0.isLive && $0.isShort) }
            .filter { !hideVideoPremieres || !$0.isUpcoming }
        return ScrollView {
            VideoGridSection(
                videos: displayVideos,
                onSelect: { video in
                    #if os(iOS)
                    playerRouter.open(video: video, api: api)
                    #else
                    selectedVideo = video
                    #endif
                }
            )
            if vm.isLoading {
                ProgressView().tint(AppTheme.Palette.accent).frame(maxWidth: .infinity).padding(AppTheme.Space.s4)
            }
        }
    }
}

import NonstopIOSCore
import SwiftUI

/// The unfinished videos at the top of Home. Shows nothing when there are none.
struct ContinueWatchingRow: View {
    let vm: ContinueWatchingViewModel
    let onSelect: (Video) -> Void

    @Environment(SettingsStore.self) private var store

    #if os(tvOS)
    private static let cardWidth: CGFloat = 360
    /// The cards that fit on the screen. See `body` for why the row does not scroll.
    private static let maxTVCards = 4
    #else
    private static let cardWidth: CGFloat = 220
    #endif

    var body: some View {
        let items = store.settings.historyState == .enabled ? vm.items : []
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: AppTheme.Space.s2) {
                Text("Continue Watching", bundle: .module)
                    .font(AppTheme.Typography.h4)
                    .foregroundStyle(AppTheme.Palette.text)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, AppTheme.Layout.pageMargin)
                #if os(tvOS)
                // A horizontal ScrollView keeps the up and down presses of the remote, which
                // traps the focus in the row (see ShortsRowSection).
                HStack(alignment: .top, spacing: videoGridRowSpacing) {
                    ForEach(items.prefix(Self.maxTVCards)) { card(for: $0) }
                }
                .padding(.horizontal, AppTheme.Layout.pageMargin)
                .accessibilityIdentifier(AccessibilityID.Feed.continueWatchingRow)
                #else
                ScrollView(.horizontal, showsIndicators: false) {
                    // Lazy, because each card on screen prefetches its video.
                    LazyHStack(alignment: .top, spacing: videoGridRowSpacing) {
                        ForEach(items) { card(for: $0) }
                    }
                    .padding(.horizontal, AppTheme.Layout.pageMargin)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(AccessibilityID.Feed.continueWatchingRow)
                #endif
            }
            .padding(.vertical, AppTheme.Space.s3)
            #if os(tvOS)
            .focusSection()
            #endif
        }
    }

    private func card(for item: ContinueWatchingItem) -> some View {
        VideoCardView(
            video: item.video,
            continueWatching: item,
            onRemoveFromContinueWatching: { Task { await vm.remove(videoId: item.id) } },
            onSelect: { onSelect(item.video) }
        )
        .frame(width: Self.cardWidth)
        .accessibilityIdentifier(AccessibilityID.Feed.continueWatchingCard(item.id))
        #if !os(tvOS)
        .onTapGesture { onSelect(item.video) }
        #endif
    }
}

/// The row above content that fills the rest of the page. Scrolls when both do not fit, as in landscape.
struct ContinueWatchingPage<Content: View>: View {
    let row: ContinueWatchingRow
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { page in
            ScrollView {
                VStack(spacing: 0) {
                    row
                    content
                }
                .frame(minHeight: page.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

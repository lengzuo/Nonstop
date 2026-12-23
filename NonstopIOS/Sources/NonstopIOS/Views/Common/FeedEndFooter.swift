import SwiftUI

enum FeedEndState: Equatable {
    case hidden
    case loadingMore
    case noMoreVideos
    case failed

    init(hasVideos: Bool, isLoadingMore: Bool, hasMorePages: Bool, didFail: Bool) {
        if !hasVideos {
            self = .hidden
        } else if isLoadingMore {
            self = .loadingMore
        } else if didFail {
            self = .failed
        } else if hasMorePages {
            self = .hidden
        } else {
            self = .noMoreVideos
        }
    }
}

struct FeedEndFooter: View {
    let state: FeedEndState
    let retry: () -> Void

    var body: some View {
        switch state {
        case .hidden:
            EmptyView()
        case .loadingMore:
            VStack(spacing: AppTheme.Space.s3) {
                ProgressView()
                    .tint(AppTheme.Palette.accent)
                caption("Loading more videos")
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AppTheme.Space.s6)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.Feed.loadingMore)
        case .noMoreVideos:
            HStack(spacing: AppTheme.Space.s3) {
                rule
                caption("No more videos")
                    .fixedSize()
                rule
            }
            .padding(.horizontal, AppTheme.Layout.pageMargin)
            .padding(.vertical, AppTheme.Space.s7)
            .accessibilityIdentifier(AccessibilityID.Feed.noMoreVideos)
        case .failed:
            VStack(spacing: AppTheme.Space.s1) {
                caption("Could not load more videos")
                Button(action: retry) {
                    Text("Try again", bundle: .module)
                        .font(AppTheme.Typography.small.weight(.semibold))
                        .foregroundStyle(AppTheme.Palette.accent)
                        .padding(.horizontal, AppTheme.Space.s4)
                        .frame(minHeight: AppTheme.Layout.minimumTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.Feed.retryLoadMore)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, AppTheme.Space.s6)
            .padding(.bottom, AppTheme.Space.s4)
            .accessibilityIdentifier(AccessibilityID.Feed.loadMoreFailed)
        }
    }

    private var rule: some View {
        Rectangle()
            .fill(AppTheme.Palette.border)
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private func caption(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(AppTheme.Typography.small)
            .foregroundStyle(AppTheme.Palette.textSecondary)
    }
}

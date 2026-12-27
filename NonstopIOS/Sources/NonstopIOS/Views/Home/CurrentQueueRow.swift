import NonstopIOSCore
import SwiftUI

/// Opens the current queue from the Playlists section of Home.
struct CurrentQueueRow: View {
    let videosCount: Int
    let onOpen: (Video) -> Void

    var body: some View {
        HStack(spacing: AppTheme.Space.s3) {
            Image(systemName: "list.number")
                .font(AppTheme.Typography.h3)
                .frame(width: AppTheme.Layout.minimumTouchTarget, height: AppTheme.Layout.minimumTouchTarget)
                .foregroundStyle(AppTheme.Palette.accent)
            VStack(alignment: .leading, spacing: AppTheme.Space.s1) {
                Text("Current Queue")
                    .font(AppTheme.Typography.bodyStrong)
                    .foregroundStyle(AppTheme.Palette.text)
                Text("\(videosCount) video\(videosCount == 1 ? "" : "s")")
                    .font(AppTheme.Typography.small)
                    .foregroundStyle(AppTheme.Palette.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(AppTheme.Typography.small)
                .foregroundStyle(AppTheme.Palette.textMuted)
        }
        .padding(.horizontal, AppTheme.Layout.pageMargin)
        .padding(.vertical, AppTheme.Space.s2)
        .contentShape(Rectangle())
        .onTapGesture {
            onOpen(Video(id: CurrentQueueStore.playlistID, title: "Current Queue", channelTitle: ""))
        }
        .accessibilityIdentifier(AccessibilityID.Feed.currentQueueRow)
        Rectangle()
            .fill(AppTheme.Palette.border)
            .frame(height: AppTheme.Layout.hairline)
            .padding(.horizontal, AppTheme.Layout.pageMargin)
    }
}

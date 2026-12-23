#if !os(tvOS)
import NonstopIOSCore
import SwiftUI

extension TOSPlayerView {
    var usesControlStrip: Bool {
        #if os(iOS)
        controlStripHeight > 0
        #else
        false
        #endif
    }

    @ViewBuilder func embedOverlays(vm: TOSPlayerViewModel) -> some View {
        #if os(macOS)
        if let segment = vm.currentToastSegment {
            sponsorToast(for: segment, vm: vm)
        }
        if let segment = vm.recentAutoSkip {
            undoAutoSkipToast(for: segment, vm: vm)
        }
        if showCommentsSheet {
            commentsOverlay(vm: vm)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.easeOut(duration: 0.2), value: showCommentsSheet)
        }
        if showChaptersSheet {
            chaptersOverlay(vm: vm)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.easeOut(duration: 0.2), value: showChaptersSheet)
        }
        #endif
    }
}

#if os(iOS)
enum TOSStripSheet {
    case more, speed, sleepTimer, comments, chapters
}

extension TOSPlayerView {
    private static var skipToastFullWidthDuration: Duration { .seconds(6) }

    func controlStripWithOverlays(vm: TOSPlayerViewModel) -> some View {
        portraitControlStrip(vm: vm)
            .accessibilityHidden(menuPanel != nil || isStripCoveredByToast(vm: vm))
            .overlay { stripOverlay(vm: vm) }
            .animation(.easeInOut(duration: 0.2), value: vm.currentToastSegment?.start)
            .animation(.easeInOut(duration: 0.2), value: compactSkipSegmentID)
            .animation(.easeInOut(duration: 0.2), value: vm.recentAutoSkip?.start)
            .task(id: vm.currentToastSegment?.stableID) {
                await compactSkipToast(
                    after: Self.skipToastFullWidthDuration, segmentID: vm.currentToastSegment?.stableID)
            }
    }

    // YouTube does not allow controls in front of its player, so in portrait all controls are in this strip.
    private func portraitControlStrip(vm: TOSPlayerViewModel) -> some View {
        PortraitControlStrip(
            identifiers: .tos,
            seekBackSeconds: store.settings.seekBackSeconds,
            seekForwardSeconds: store.settings.seekForwardSeconds,
            hasPrevious: vm.hasPrevious,
            hasNext: vm.hasNext,
            onBack: { tosState.minimize() },
            onPrevious: { vm.playPrevious() },
            onSeekBack: { vm.seekRelative(-Double(store.settings.seekBackSeconds)) },
            onSeekForward: { vm.seekRelative(Double(store.settings.seekForwardSeconds)) },
            onNext: { vm.playNext() },
            onFullScreen: { enterFullScreen() },
            trailing: {
                if let segment = compactSkipSegment(vm: vm) {
                    compactSkipButton(for: segment, vm: vm)
                }
                moreButton(vm: vm)
            }
        )
    }

    private func compactSkipSegment(vm: TOSPlayerViewModel) -> SponsorSegment? {
        guard let segment = vm.currentToastSegment, segment.stableID == compactSkipSegmentID else { return nil }
        return segment
    }

    private func fullWidthSkipSegment(vm: TOSPlayerViewModel) -> SponsorSegment? {
        guard let segment = vm.currentToastSegment, segment.stableID != compactSkipSegmentID else { return nil }
        return segment
    }

    private func isStripCoveredByToast(vm: TOSPlayerViewModel) -> Bool {
        gestureHUD == nil && (fullWidthSkipSegment(vm: vm) != nil || vm.recentAutoSkip != nil)
    }

    private func compactSkipToast(after delay: Duration, segmentID: String?) async {
        compactSkipSegmentID = nil
        guard let segmentID else { return }
        do {
            try await Task.sleep(for: delay)
        } catch {
            return
        }
        compactSkipSegmentID = segmentID
    }

    func compactSkipButton(for segment: SponsorSegment, vm: TOSPlayerViewModel) -> some View {
        Button {
            vm.skipManually(segment)
        } label: {
            Text("Skip", bundle: .module)
                .font(AppTheme.Typography.smallStrong)
                .foregroundStyle(AppTheme.Palette.onAccent)
                .lineLimit(1)
                .minimumScaleFactor(PortraitControlStripLayout.labelMinimumScale)
                .padding(.horizontal, AppTheme.Space.s3)
                .frame(minHeight: AppTheme.Layout.minimumTouchTarget)
                .background(AppTheme.Palette.accentFill, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(skipLabel(for: segment.category))
        .accessibilityIdentifier(AccessibilityID.TOSPlayer.skipToast)
        .transition(.opacity)
    }

    @ViewBuilder private func stripOverlay(vm: TOSPlayerViewModel) -> some View {
        if let gestureHUD {
            StripGestureHUD(info: gestureHUD)
                .transition(.opacity)
        } else if let segment = fullWidthSkipSegment(vm: vm) {
            stripToast(
                title: skipLabel(for: segment.category), symbol: AppSymbol.skipForward,
                identifier: AccessibilityID.TOSPlayer.skipToast, onReport: { reportSegment(segment, vm: vm) },
                action: { vm.skipManually(segment) }
            )
        } else if let segment = vm.recentAutoSkip {
            stripToast(
                title: String(localized: "\(skippedLabel(for: segment.category)) — Undo", bundle: .module),
                symbol: AppSymbol.undo, identifier: AccessibilityID.TOSPlayer.undoAutoSkipToast,
                onReport: { reportSegment(segment, vm: vm) }, action: { vm.undoAutoSkip() }
            )
        }
    }

    private func stripToast(
        title: String, symbol: String, identifier: String, onReport: @escaping () -> Void,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: AppTheme.Space.s2) {
            Button(action: onReport) {
                Image(systemName: AppSymbol.report)
                    .font(AppTheme.Typography.smallStrong)
                    .foregroundStyle(AppTheme.Palette.text)
                    .frame(
                        width: AppTheme.Layout.minimumTouchTarget, height: AppTheme.Layout.minimumTouchTarget
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Report Incorrect Segment", bundle: .module))
            .accessibilityIdentifier(AccessibilityID.TOSPlayer.reportSegmentButton)
            Spacer(minLength: 0)
            Button(action: action) {
                Label(title, systemImage: symbol)
                    .font(AppTheme.Typography.smallStrong)
                    .foregroundStyle(AppTheme.Palette.onAccent)
                    .lineLimit(1)
                    .minimumScaleFactor(PortraitControlStripLayout.labelMinimumScale)
                    .padding(.horizontal, AppTheme.Space.s4)
                    .frame(minHeight: AppTheme.Layout.minimumTouchTarget)
                    .background(AppTheme.Palette.accentFill, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, AppTheme.Space.s2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.Palette.background)
        .dynamicTypeSize(...PortraitControlStripLayout.maximumTypeSize)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    func panelBelowVideo(vm: TOSPlayerViewModel) -> some View {
        menuPanel.map { panelContent($0, vm: vm) }
    }

    func sidePanel(vm: TOSPlayerViewModel) -> AnyView? {
        guard !usesControlStrip, let panel = menuPanel else { return nil }
        return AnyView(panelContent(panel, vm: vm).playerSidePanelStyle())
    }

    @ViewBuilder private func panelContent(_ panel: TOSStripSheet, vm: TOSPlayerViewModel) -> some View {
        switch panel {
        case .more: morePanel(vm: vm)
        case .speed: speedPanel(vm: vm)
        case .sleepTimer: sleepTimerPanel(vm: vm)
        case .comments:
            PlayerCommentsSheet(
                comments: vm.comments.comments,
                isLoading: vm.comments.isLoading,
                accessibilityId: AccessibilityID.TOSPlayer.commentsOverlay,
                onDismiss: { menuPanel = nil }
            )
        case .chapters:
            PlayerChaptersSheet(
                chapters: vm.chapters,
                accessibilityId: AccessibilityID.TOSPlayer.chaptersOverlay,
                rowAccessibilityId: { AccessibilityID.TOSPlayer.chapterRow(id: $0.id) },
                onSelect: { chapter in
                    vm.seekTo(chapter.startTime)
                    menuPanel = nil
                },
                onDismiss: { menuPanel = nil }
            )
        }
    }
}
#else
extension TOSPlayerView {
    func sidePanel(vm: TOSPlayerViewModel) -> AnyView? { nil }
}
#endif
#endif

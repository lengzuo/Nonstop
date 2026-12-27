import NonstopIOSCore
import SwiftUI
import os

#if canImport(UIKit)
import UIKit
#endif

private let menuLog = CrashlyticsLogger(category: "PlayerMenu")

// Measures the natural height of moreMenuItems so the sheet hugs its content
// instead of always expanding to moreMenuMaxHeight.
private struct MoreMenuContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - PlayerView overlay sheets

extension PlayerView {

    // MARK: - Overlay stack

    /// All picker / sheet overlays rendered inside the player ZStack.
    /// Consolidating them here caps the 8-branch ModifiedContent type tree in a single
    /// compiled function, reducing __swift5_typeref size in the binary.
    #if !os(iOS)
    @ViewBuilder var overlayStack: some View {
        if showMoreMenu {
            moreMenuOverlay
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.easeOut(duration: 0.2), value: showMoreMenu)
        }
        if showSpeedPicker {
            speedPickerOverlay
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.easeOut(duration: 0.2), value: showSpeedPicker)
        }
        if showQualityPicker {
            qualityPickerOverlay
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.easeOut(duration: 0.2), value: showQualityPicker)
        }
        if showCaptionPicker {
            captionPickerOverlay
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.easeOut(duration: 0.2), value: showCaptionPicker)
        }
        if showAudioTrackPicker {
            audioTrackPickerOverlay
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.easeOut(duration: 0.2), value: showAudioTrackPicker)
        }
        if showSleepTimerPicker {
            sleepTimerPickerOverlay
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.easeOut(duration: 0.2), value: showSleepTimerPicker)
        }
        if showDescriptionSheet {
            descriptionOverlay
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.easeOut(duration: 0.2), value: showDescriptionSheet)
        }
        if showCommentsSheet {
            commentsOverlay
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.easeOut(duration: 0.2), value: showCommentsSheet)
        }
    }

    // MARK: - More menu overlay

    /// Pure-SwiftUI bottom sheet combining all top-bar controls + Share/Download.
    /// Rendered inside the player's ZStack so no UIKit sheet presentation
    /// fires onDisappear and teardowns the action sheet mid-animation.
    var moreMenuOverlay: some View {
        let currentVideo = vm.playerInfo?.video ?? video
        menuLog.notice(
            "[moreMenu] rendering — video=\(currentVideo.id) availableFormats=\(vm.availableFormats.count) isSignedIn=\(authService.isSignedIn)"
        )
        return ZStack(alignment: .bottom) {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture {
                    menuLog.notice("[moreMenu] background tap — dismissing")
                    showMoreMenu = false
                }

            // ScrollView capped at moreMenuMaxHeight to avoid GeometryReader/containerRelativeFrame
            // feedback loops that crash SwiftUI's AttributeGraph (SIGSEGV/SIGBUS recursion).
            // Previously this used ViewThatFits with duplicate moreMenuItems references; that pattern
            // causes AttributeGraph EXC_BAD_ACCESS when SwiftUI evaluates both alternatives and the
            // shared @ViewBuilder identity produces a graph cycle. Using a single ScrollView path
            // is safe because .frame(maxHeight:) already caps the height appropriately.
            ScrollView {
                moreMenuItems
                    // Measure the VStack's natural height one pass before the
                    // containing frame is applied, so the sheet hugs its content.
                    .background(
                        GeometryReader { proxy in
                            Color.clear.preference(
                                key: MoreMenuContentHeightKey.self,
                                value: proxy.size.height
                            )
                        }
                    )
            }
            .accessibilityIdentifier("player.moreMenu.scrollView")
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.large))
            .onPreferenceChange(MoreMenuContentHeightKey.self) { moreMenuContentHeight = $0 }
            // Height = natural content height capped at moreMenuMaxHeight.
            // Falls back to moreMenuMaxHeight on the first render (before the
            // preference arrives), then snaps to the correct size on the next pass.
            .frame(
                maxWidth: moreMenuPortraitWidth,
                maxHeight: moreMenuContentHeight > 0 ? min(moreMenuContentHeight, moreMenuMaxHeight) : moreMenuMaxHeight
            )
            #if os(tvOS)
            // Native SwiftUI focus handles D-pad navigation via the .focused() bindings
            // on each row button. onMoveCommand was removed because it caused a double-step
            // bug: both onMoveCommand and the native focus engine responded to the same
            // D-pad event, advancing focus twice per press.
            .onExitCommand {
                menuLog.notice("[moreMenu] onExitCommand fired — dismissing via Menu button")
                showMoreMenu = false
            }
            .onAppear {
                menuLog.notice("[moreMenu] overlay appeared — native tvOS focus via .focused() bindings")
            }
            .onDisappear {
                menuLog.notice("[moreMenu] overlay disappeared")
            }
            #endif
            .padding(.horizontal, AppTheme.Space.s2)
            .safeAreaPadding(.horizontal)
            .safeAreaPadding(.bottom)
            .padding(.bottom, AppTheme.Space.s2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .ignoresSafeArea()
        #if os(tvOS)
        .focusScope(moreMenuNamespace)
        #endif
    }

    #endif

    @ViewBuilder var moreMenuItems: some View {
        #if !os(iOS)
        let currentVideo = vm.playerInfo?.video ?? video
        #endif
        VStack(spacing: 0) {
            #if !os(iOS)
            if !currentVideo.hasPlaceholderTitle {
                VStack(spacing: AppTheme.Space.s1) {
                    Text(currentVideo.title)
                        .font(.subheadline).fontWeight(.semibold)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    if !currentVideo.channelTitle.isEmpty {
                        Text(currentVideo.channelTitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AppTheme.Space.s4)
                .padding(.vertical, AppTheme.Space.s3)
                Divider()
            }
            #endif
            #if !os(macOS)
            moreMenuSpeedRow
            moreMenuQualityRow
            #endif
            moreMenuLikeDislikeRow
            moreMenuShareRow
            #if !os(macOS)
            moreMenuSleepTimerRow
            moreMenuAudioOnlyRow
            #endif
            #if os(iOS)
            moreMenuAirPlayRow
            #endif
            moreMenuQueueShuffleRow
            moreMenuDownloadRow
            moreMenuCaptionsRow
            #if !os(tvOS)
            moreMenuTranscriptRow
            #endif
            moreMenuAudioTrackRow
            moreMenuDescriptionRow
            moreMenuCommentsRow
            moreMenuStatsForNerdsRow
            #if !os(iOS)
            moreMenuCancelRow
            #endif
        }
        .frame(maxWidth: .infinity)
        #if os(iOS)
        .font(AppTheme.Typography.body)
        #else
        .font(.subheadline)
        #endif
    }

    private var moreMenuMaxHeight: CGFloat {
        520
    }

    var moreMenuPortraitWidth: CGFloat {
        .infinity
    }

    // MARK: - More menu rows
    //
    // Each row is a @ViewBuilder var so its type tree is a separate compiled function,
    // reducing moreMenuOverlay from one ~10.5 KB symbol to many ~1 KB symbols.

    @ViewBuilder private var moreMenuSpeedRow: some View {
        Button {
            menuLog.notice("[moreMenu] Speed row tapped — closing moreMenu, opening speedPicker")
            showMoreMenu = false
            showSpeedPicker = true
        } label: {
            HStack {
                Label("Playback Speed", systemImage: "speedometer")
                Spacer()
                Text(PlaybackSpeedText.compact(store.settings.playbackSpeed))
                    .foregroundStyle(.secondary)
            }
            .padding(AppTheme.Space.s4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityIdentifier("player.moreMenu.speedRow")
        #if os(tvOS)
        .background(moreMenuFocusedRow == .speed ? Color.gray.opacity(0.35) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
        .focused($moreMenuFocusedRow, equals: .speed)
        .prefersDefaultFocus(in: moreMenuNamespace)
        #endif
        Divider()
    }

    #if !os(macOS)
    private var shouldShowQualityInMoreMenu: Bool {
        #if os(tvOS)
        !vm.availableFormats.isEmpty
        #else
        !vm.availableFormats.isEmpty && !vm.isAudioOnlyMode
        #endif
    }

    @ViewBuilder private var moreMenuQualityRow: some View {
        if shouldShowQualityInMoreMenu {
            Button {
                menuLog.notice("[moreMenu] Quality row tapped — closing moreMenu, opening qualityPicker")
                showMoreMenu = false
                showQualityPicker = true
            } label: {
                HStack {
                    Label("Quality", systemImage: "film.stack")
                    Spacer()
                    Text(
                        vm.selectedFormat?.qualityLabel
                            ?? (vm.pendingQualityLabel.isEmpty ? "Auto" : vm.pendingQualityLabel)
                    )
                    .foregroundStyle(.secondary)
                }
                .padding(AppTheme.Space.s4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .accessibilityIdentifier("player.moreMenu.qualityRow")
            #if os(tvOS)
            .background(moreMenuFocusedRow == .quality ? Color.gray.opacity(0.35) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
            .focused($moreMenuFocusedRow, equals: .quality)
            #endif
            Divider()
        }
    }
    #endif

    private var shouldShowAudioTrackInMoreMenu: Bool {
        #if !os(macOS)
        vm.availableAudioTracks.count > 1
        #else
        vm.availableAudioTracks.count > 1 && !vm.controlsVisible
        #endif
    }

    @ViewBuilder private var moreMenuLikeDislikeRow: some View {
        if authService.isSignedIn {
            HStack(spacing: 0) {
                Button {
                    vm.like()
                    showMoreMenu = false
                } label: {
                    Label(
                        vm.likeStatus == .like ? "Liked" : "Like",
                        systemImage: vm.likeStatus == .like
                            ? "\(AppSymbol.thumbsUp).fill" : AppSymbol.thumbsUp
                    )
                    .frame(maxWidth: .infinity)
                    .padding(AppTheme.Space.s4)
                    .foregroundStyle(vm.likeStatus == .like ? Color.accentColor : .primary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("player.moreMenu.likeRow")
                #if os(tvOS)
                .background(moreMenuFocusedRow == .like ? Color.gray.opacity(0.35) : .clear)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
                .focused($moreMenuFocusedRow, equals: .like)
                #endif
                Divider().frame(height: 44)
                Button {
                    vm.dislike()
                    showMoreMenu = false
                } label: {
                    Label(
                        vm.likeStatus == .dislike ? "Disliked" : "Dislike",
                        systemImage: vm.likeStatus == .dislike
                            ? "\(AppSymbol.thumbsDown).fill" : AppSymbol.thumbsDown
                    )
                    .frame(maxWidth: .infinity)
                    .padding(AppTheme.Space.s4)
                    .foregroundStyle(vm.likeStatus == .dislike ? Color.accentColor : .primary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("player.moreMenu.dislikeRow")
                #if os(tvOS)
                .background(moreMenuFocusedRow == .dislike ? Color.gray.opacity(0.35) : .clear)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
                .focused($moreMenuFocusedRow, equals: .dislike)
                #endif
            }
            Divider()
        }
    }

    @ViewBuilder private var moreMenuSleepTimerRow: some View {
        Button {
            menuLog.notice("[moreMenu] Sleep Timer row tapped — closing moreMenu, opening sleepTimerPicker")
            showMoreMenu = false
            showSleepTimerPicker = true
        } label: {
            HStack {
                Label("Sleep Timer", systemImage: "moon.zzz")
                Spacer()
                if let mins = vm.sleepTimerMinutes {
                    Text("\(mins) min")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Off")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(AppTheme.Space.s4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityIdentifier("player.moreMenu.sleepTimerRow")
        #if os(tvOS)
        .background(moreMenuFocusedRow == .sleepTimer ? Color.gray.opacity(0.35) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
        .focused($moreMenuFocusedRow, equals: .sleepTimer)
        #endif
        Divider()
    }

    @ViewBuilder private var moreMenuAudioOnlyRow: some View {
        Button {
            menuLog.notice(
                "[moreMenu] Audio-Only row tapped — toggling audioOnlyMode: \(store.settings.audioOnlyMode) → \(!store.settings.audioOnlyMode)"
            )
            vm.toggleAudioOnlyLive()
            store.settings.audioOnlyMode = vm.isAudioOnlyMode
            showMoreMenu = false
        } label: {
            HStack {
                Label(
                    store.settings.audioOnlyMode
                        ? String(localized: "Audio-Only (On)", bundle: .module)
                        : String(localized: "Audio-Only", bundle: .module),
                    systemImage: AppSymbol.audioOnly
                )
                Spacer()
                if store.settings.audioOnlyMode {
                    Image(systemName: AppSymbol.checkmark)
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(AppTheme.Space.s4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityIdentifier("player.moreMenu.audioOnlyRow")
        #if os(tvOS)
        .background(moreMenuFocusedRow == .audioOnly ? Color.gray.opacity(0.35) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
        .focused($moreMenuFocusedRow, equals: .audioOnly)
        #endif
        Divider()
    }

    #if os(iOS)
    @ViewBuilder private var moreMenuAirPlayRow: some View {
        HStack {
            Label {
                Text(verbatim: "AirPlay")  // verbatim: brand name
            } icon: {
                Image(systemName: AppSymbol.airPlay)
            }
            Spacer()
        }
        .padding()
        .accessibilityHidden(true)
        .overlay { AirPlayRoutePickerView() }
        Divider()
    }
    #endif

    @ViewBuilder private var moreMenuQueueShuffleRow: some View {
        if (vm.playerInfo?.video ?? video).playlistId == CurrentQueueStore.playlistID {
            Button {
                menuLog.notice(
                    "[moreMenu] Queue Shuffle row tapped — toggling queueShuffleEnabled: \(store.settings.queueShuffleEnabled) → \(!store.settings.queueShuffleEnabled)"
                )
                store.settings.queueShuffleEnabled.toggle()
                showMoreMenu = false
            } label: {
                HStack {
                    Label(
                        store.settings.queueShuffleEnabled
                            ? String(localized: "Shuffle Queue (On)", bundle: .module)
                            : String(localized: "Shuffle Queue", bundle: .module),
                        systemImage: "shuffle"
                    )
                    Spacer()
                    if store.settings.queueShuffleEnabled {
                        Image(systemName: AppSymbol.checkmark)
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .padding(AppTheme.Space.s4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .accessibilityIdentifier("player.moreMenu.queueShuffleRow")
            #if os(tvOS)
            .background(moreMenuFocusedRow == .queueShuffle ? Color.gray.opacity(0.35) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
            .focused($moreMenuFocusedRow, equals: .queueShuffle)
            #endif
            Divider()
        }
    }

    @ViewBuilder private var moreMenuDownloadRow: some View {
        #if !os(tvOS) && ENABLE_DOWNLOADS
        Button {
            showMoreMenu = false
            downloadService.download(video: vm.playerInfo?.video ?? video)
        } label: {
            Group {
                if downloadService.state.isActive {
                    Label("Downloading…", systemImage: AppSymbol.download)
                } else {
                    Label("Download to Gallery", systemImage: AppSymbol.download)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppTheme.Space.s4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .disabled(downloadService.state.isActive)
        .accessibilityIdentifier("player.moreMenu.downloadButton")
        Divider()
        #endif
    }

    #if !os(tvOS)
    @ViewBuilder private var moreMenuTranscriptRow: some View {
        Button {
            showMoreMenu = false
            showTranscript = true
        } label: {
            HStack {
                Label("Transcript", systemImage: AppSymbol.transcript)
                Spacer()
            }
            .padding(AppTheme.Space.s4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityIdentifier(AccessibilityID.Transcript.moreMenuRow)
        Divider()
    }
    #endif

    @ViewBuilder private var moreMenuCaptionsRow: some View {
        if !vm.availableCaptions.isEmpty {
            Button {
                showMoreMenu = false
                showCaptionPicker = true
            } label: {
                HStack {
                    Label("Captions", systemImage: "captions.bubble")
                    Spacer()
                    Text(
                        vm.selectedCaption.map {
                            $0.isAutoGenerated ? "\($0.name) (auto)" : $0.name
                        } ?? "Off"
                    )
                    .foregroundStyle(.secondary)
                }
                .padding(AppTheme.Space.s4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .accessibilityIdentifier("player.moreMenu.captionsRow")
            #if os(tvOS)
            .background(moreMenuFocusedRow == .captions ? Color.gray.opacity(0.35) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
            .focused($moreMenuFocusedRow, equals: .captions)
            #endif
            Divider()
        }
    }

    @ViewBuilder private var moreMenuAudioTrackRow: some View {
        if shouldShowAudioTrackInMoreMenu {
            Button {
                showMoreMenu = false
                showAudioTrackPicker = true
            } label: {
                HStack {
                    Label("Audio Track", systemImage: "waveform")
                    Spacer()
                    Text(
                        vm.selectedAudioTrack.map {
                            $0.isOriginal ? "\($0.name) (Original)" : $0.name
                        } ?? "Auto"
                    )
                    .foregroundStyle(.secondary)
                }
                .padding(AppTheme.Space.s4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .accessibilityIdentifier("player.moreMenu.audioTrackRow")
            #if os(tvOS)
            .background(moreMenuFocusedRow == .audioTrack ? Color.gray.opacity(0.35) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
            .focused($moreMenuFocusedRow, equals: .audioTrack)
            #endif
            Divider()
        }
    }

    @ViewBuilder private var moreMenuDescriptionRow: some View {
        let currentVideo = vm.playerInfo?.video ?? video
        if !(currentVideo.description ?? "").isEmpty {
            Button {
                showMoreMenu = false
                showDescriptionSheet = true
            } label: {
                Label("Description", systemImage: "text.alignleft")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppTheme.Space.s4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .accessibilityIdentifier("player.moreMenu.descriptionRow")
            #if os(tvOS)
            .background(moreMenuFocusedRow == .description ? Color.gray.opacity(0.35) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
            .focused($moreMenuFocusedRow, equals: .description)
            #endif
            Divider()
        }
    }

    @ViewBuilder private var moreMenuCommentsRow: some View {
        Button {
            showMoreMenu = false
            showCommentsSheet = true
            loadComments()
        } label: {
            Label("Comments", systemImage: "bubble.left.and.bubble.right")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(AppTheme.Space.s4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityIdentifier("player.moreMenu.commentsRow")
        #if os(tvOS)
        .background(moreMenuFocusedRow == .comments ? Color.gray.opacity(0.35) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
        .focused($moreMenuFocusedRow, equals: .comments)
        #endif
        Divider()
    }

    @ViewBuilder private var moreMenuStatsForNerdsRow: some View {
        Button {
            vm.toggleStatsForNerds()
            showMoreMenu = false
        } label: {
            HStack {
                Label("Stats for Nerds", systemImage: "chart.bar.xaxis")
                Spacer()
                if vm.statsForNerdsVisible {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppTheme.Space.s4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityIdentifier("player.moreMenu.statsForNerds")
        #if os(tvOS)
        .background(moreMenuFocusedRow == .statsForNerds ? Color.gray.opacity(0.35) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
        .focused($moreMenuFocusedRow, equals: .statsForNerds)
        #endif
        Divider()
    }

    #if !os(iOS)
    @ViewBuilder private var moreMenuCancelRow: some View {
        Button {
            showMoreMenu = false
        } label: {
            Text("Cancel")
                .frame(maxWidth: .infinity)
                .padding(AppTheme.Space.s4)
                .fontWeight(.semibold)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityIdentifier("player.moreMenu.cancel")
        #if os(tvOS)
        .background(moreMenuFocusedRow == .cancel ? Color.gray.opacity(0.35) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.medium))
        .focused($moreMenuFocusedRow, equals: .cancel)
        #endif
    }
    #endif
}

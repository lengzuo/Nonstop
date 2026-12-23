#if !os(tvOS)
import NonstopIOSCore
import SwiftUI

extension PlayerView {

    var playerStage: some View {
        TranscriptSplitLayout(isPanelPresented: isSidePanelPresented) {
            playerContentView
        } panel: {
            #if os(iOS)
            sidePanel
            #else
            transcriptPanel
            #endif
        }
        .background(Color.black.ignoresSafeArea())
        #if os(iOS)
        .playerPanelBelowVideo(
            isPresented: usesControlStrip && presentedStripSheet.wrappedValue != nil,
            onDismiss: { presentedStripSheet.wrappedValue = nil },
            panel: { panelBelowVideo }
        )
        .task { await openSleepTimerPickerForUITesting() }
        #else
        .overlay { ZStack { overlayStack } }
        #endif
        .onChange(of: showTranscript) {
            if showTranscript {
                selectTranscriptCaption()
            } else {
                vm.captionsManager.endTranscriptSelection()
            }
        }
        .onChange(of: vm.availableCaptions) {
            if showTranscript { selectTranscriptCaption() }
        }
        .onDisappear { vm.captionsManager.endTranscriptSelection() }
    }

    private var isSidePanelPresented: Bool {
        #if os(iOS)
        !usesControlStrip && presentedStripSheet.wrappedValue != nil
        #else
        showTranscript
        #endif
    }

    private var isTranscriptLoading: Bool {
        vm.captionsManager.isLoadingCues || (vm.isLoading && vm.availableCaptions.isEmpty)
    }

    var transcriptPanel: some View {
        VStack(spacing: 0) {
            transcriptHeader
            Divider().ignoresSafeArea(edges: .horizontal)
            PlayerTranscript(vm: vm, isLoading: isTranscriptLoading)
        }
        .background(AppTheme.Palette.surface.ignoresSafeArea())
        .tint(AppTheme.Palette.accent)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Transcript.panel)
    }

    private func selectTranscriptCaption() {
        vm.captionsManager.selectTranscriptCaption(
            preferredLanguage: store.settings.preferredCaptionLanguage,
            currentTime: vm.currentTime
        )
    }

    private var transcriptHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: AppTheme.Space.s1) {
                Text("Transcript")
                    .font(.headline)
                if let track = vm.selectedCaption {
                    Text(track.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button {
                showTranscript = false
            } label: {
                Image(systemName: AppSymbol.xmarkCircle)
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close transcript")
            .accessibilityIdentifier(AccessibilityID.Transcript.closeButton)
        }
        .padding(.leading, AppTheme.Space.s4)
        .padding(.trailing, AppTheme.Space.s2)
        .padding(.vertical, AppTheme.Space.s1)
    }
}

private struct PlayerTranscript: View {
    let vm: PlaybackViewModel
    let isLoading: Bool

    var body: some View {
        TranscriptView(
            cues: vm.captionsManager.transcriptCues,
            currentTime: vm.currentTime,
            isLoading: isLoading,
            onSeek: { vm.seek(to: $0) }
        )
    }
}
#endif

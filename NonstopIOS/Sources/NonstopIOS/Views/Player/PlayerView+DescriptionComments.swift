import NonstopIOSCore
import SwiftUI

extension PlayerView {
    // MARK: - Description overlay

    var descriptionOverlay: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture { showDescriptionSheet = false }

            descriptionPanel
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.large))
                #if os(tvOS)
            .focusScope(descriptionOverlayNamespace)
            .onExitCommand { showDescriptionSheet = false }
                #endif
                .padding(.horizontal, AppTheme.Space.s2)
                .safeAreaPadding(.horizontal)
                .padding(.bottom, AppTheme.Space.s2)
        }
        .ignoresSafeArea()
    }

    var descriptionPanel: some View {
        let currentVideo = vm.playerInfo?.video ?? video
        let description = currentVideo.description ?? ""
        return VStack(spacing: 0) {
            HStack {
                Button {
                    showDescriptionSheet = false
                } label: {
                    Image(systemName: AppSymbol.xmark)
                        .font(AppTheme.Typography.bodyStrong)
                        .padding(AppTheme.Space.s3)
                }
                .buttonStyle(.plain)
                Spacer()
                Text("Description", bundle: .module)
                    .font(AppTheme.Typography.bodyStrong)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, AppTheme.Space.s1)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.Space.s3) {
                    Text(currentVideo.title)
                        .font(.headline)
                    if !currentVideo.channelTitle.isEmpty {
                        Text(currentVideo.channelTitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if !description.isEmpty {
                        LinkedText(description, detectsURLs: true)
                            .font(.body)
                    } else {
                        Text("No description available.", bundle: .module)
                            .font(AppTheme.Typography.body)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(AppTheme.Space.s4)
            }
            .frame(maxHeight: pickerListHeight(400))
        }
    }

    // MARK: - Comments overlay

    var commentsOverlay: some View {
        #if os(tvOS)
        CommentsOverlayView(
            comments: vm.comments.comments,
            isLoading: vm.comments.isLoading,
            onDismiss: { showCommentsSheet = false },
            focusNamespace: commentsOverlayNamespace
        )
        #else
        CommentsOverlayView(
            comments: vm.comments.comments,
            isLoading: vm.comments.isLoading,
            onDismiss: { showCommentsSheet = false }
        )
        #endif
    }

    // MARK: - Comments loading

    func loadComments() {
        let videoId = (vm.playerInfo?.video ?? video).id
        vm.comments.load(videoId: videoId)
    }
}

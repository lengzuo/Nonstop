import Foundation

/// Notification subscriptions that end when their owner is released.
///
/// SwiftUI builds and discards view models each time it runs a view's `init`, so a view model
/// must not start an observer that outlives it. Keep one instance in the view model, and
/// capture `self` weakly in each handler.
@MainActor
final class NotificationObservers {
    private let center: NotificationCenter
    // Changed only on the main actor; `deinit` reads it when no other reference exists.
    nonisolated(unsafe) private var tokens: [any NSObjectProtocol] = []

    init(center: NotificationCenter = .default) {
        self.center = center
    }

    deinit {
        tokens.forEach(center.removeObserver)
    }

    func observe(_ name: Notification.Name, handler: @escaping @MainActor (Notification) -> Void) {
        tokens.append(
            center.addObserver(forName: name, object: nil, queue: .main) { note in
                // `queue: .main` runs this block on the main thread.
                nonisolated(unsafe) let note = note
                MainActor.assumeIsolated { handler(note) }
            })
    }

    func onHideVideo(_ handler: @escaping @MainActor (_ videoId: String) -> Void) {
        observe(.hideVideoFromFeed) { note in
            guard let videoId = note.userInfo?["videoId"] as? String else { return }
            handler(videoId)
        }
    }

    func onHideChannel(_ handler: @escaping @MainActor (_ channelId: String) -> Void) {
        observe(.hideChannelFromFeed) { note in
            guard let channelId = note.userInfo?["channelId"] as? String else { return }
            handler(channelId)
        }
    }

    func onWatchLaterChange(_ handler: @escaping @MainActor (_ videoId: String, _ added: Bool) -> Void) {
        observe(.watchLaterDidChange) { note in
            guard let videoId = note.userInfo?["videoId"] as? String else { return }
            handler(videoId, note.userInfo?["added"] as? Bool ?? false)
        }
    }

    func onActiveChannelChange(_ handler: @escaping @MainActor () -> Void) {
        observe(.activeChannelDidChange) { _ in handler() }
    }
}

import Foundation
import Testing

@testable import NonstopIOSCore

@Suite("View models stop their notification observers at release")
@MainActor
struct ViewModelReleaseTests {

    @Test("A released view model leaves no observer behind")
    func releasedOwnerStopsItsObservers() async {
        let name = Notification.Name("test.release.\(UUID().uuidString)")
        let center = NotificationCenter()
        var received = 0
        var observers: NotificationObservers? = NotificationObservers(center: center)
        observers?.observe(name) { _ in received += 1 }

        center.post(name: name, object: nil)
        #expect(received == 1)

        observers = nil
        center.post(name: name, object: nil)
        #expect(received == 1)
    }

    @Test("Each feed view model is released when its owner drops it")
    func feedViewModelsAreReleased() {
        let api = MockInnerTubeAPI()
        weak var home: HomeViewModel?
        weak var browse: BrowseViewModel?
        weak var channel: ChannelViewModel?
        weak var playlist: PlaylistViewModel?
        do {
            let owned = (
                HomeViewModel(api: api), BrowseViewModel(api: api), ChannelViewModel(api: api),
                PlaylistViewModel(api: api)
            )
            home = owned.0
            browse = owned.1
            channel = owned.2
            playlist = owned.3
            #expect(home != nil)
        }
        #expect(home == nil)
        #expect(browse == nil)
        #expect(channel == nil)
        #expect(playlist == nil)
    }
}

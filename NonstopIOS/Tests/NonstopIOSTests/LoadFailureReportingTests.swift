import Foundation
import Testing

@testable import NonstopIOS
@testable import NonstopIOSCore

@MainActor
@Suite("A load reports a failure to the router only before its first ready item (ADR-0007)")
struct LoadFailureReportingTests {

    private func makeViewModel(reports: @escaping (Video) -> Void) -> PlaybackViewModel {
        let vm = PlaybackViewModel()
        vm.currentVideo = Video(id: "abc", title: "Test", channelTitle: "Ch", thumbnailURL: nil)
        vm.onLoadFailure = { video, _ in reports(video) }
        return vm
    }

    @Test func errorBeforeAnyReadyItemIsReported() {
        var reported: [String] = []
        let vm = makeViewModel { reported.append($0.id) }
        vm.error = URLError(.badServerResponse)
        #expect(reported == ["abc"])
    }

    @Test func errorAfterTheFirstReadyItemIsNotReported() {
        var reported: [String] = []
        let vm = makeViewModel { reported.append($0.id) }
        vm.markItemReady()
        vm.error = URLError(.badServerResponse)
        #expect(reported.isEmpty)
    }

    @Test func loadWithoutAReadyItemIsReportedWhenTheStartLimitEnds() async {
        var failures: [AVPlayerLoadFailure] = []
        let vm = makeViewModel { _ in }
        vm.onLoadFailure = { _, failure in failures.append(failure) }

        vm.watchStartBudget(.zero)
        await vm.startBudgetTask?.value

        #expect(failures == [.startTimedOut])
    }

    @Test func startLimitOfAnEarlierLoadDoesNotEndALaterLoadOfTheSameVideo() async throws {
        var failures: [AVPlayerLoadFailure] = []
        let vm = makeViewModel { _ in }
        vm.onLoadFailure = { _, failure in failures.append(failure) }
        let video = try #require(vm.currentVideo)
        vm.watchStartBudget(.milliseconds(50))
        let firstLimit = try #require(vm.startBudgetTask)

        vm.load(video: Video(id: "other", title: "Other", channelTitle: "Ch", thumbnailURL: nil))
        vm.load(video: video)
        await firstLimit.value

        #expect(!failures.contains(.startTimedOut))
    }
}

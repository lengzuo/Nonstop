import XCTest

// MARK: - HomeInteractionsUITests
//
// Combined from SearchUITests (13 tests) + WatchLaterContextMenuUITests (3 tests).
// All tests share a single app launch with --uitesting.
//
// SearchUITests: search bar, suggestions, filters, results, player open, history.
// WatchLaterContextMenuUITests: context-menu regression for browse/edit_playlist (#fix).

final class HomeInteractionsUITests: XCTestCase {

    // MARK: - Shared app lifecycle

    private static var sharedApp: XCUIApplication!
    private var app: XCUIApplication { HomeInteractionsUITests.sharedApp }

    override class func setUp() {
        super.setUp()
        sharedApp = XCUIApplication()
        sharedApp.launchArguments += ["--uitesting", "--uitesting-disable-tos-player-on-ios"]
        sharedApp.launch()
    }

    override class func tearDown() {
        sharedApp.terminate()
        sharedApp = nil
        super.tearDown()
    }

    // MARK: - Per-test reset

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        // Dismiss any alert left by a previous test (e.g. Watch Later success/error).
        let alert = app.alerts.firstMatch
        if alert.waitForExistence(timeout: 1) {
            let okButton = alert.buttons["OK"].firstMatch
            if okButton.exists { okButton.tap() } else { alert.buttons.firstMatch.tap() }
        }
        // Dismiss player if open.
        let backButton = app.buttons["player.backButton"].firstMatch
        if backButton.waitForExistence(timeout: 2) {
            backButton.tap()
            _ = app.buttons["Home"].waitForExistence(timeout: 3)
        }
        // Dismiss mini-player if present.
        let closeButton = app.buttons["miniPlayer.closeButton"].firstMatch
        if closeButton.waitForExistence(timeout: 2) {
            closeButton.tap()
        }
        // Navigate to Home tab to dismiss any active keyboard (left by search tests)
        // and ensure the home feed is visible before WatchLater tests need it.
        UITestHelpers.tapTab(named: "Home", in: app)
    }

    // MARK: - Search helpers

    private func openSearch() {
        UITestHelpers.tapTab(named: "Search", in: app)
    }

    private var searchBar: XCUIElement {
        app.textFields["search.bar"]
    }

    /// Navigates to Search, clears any previous query, types `query`, and submits.
    private func search(for query: String) {
        openSearch()
        let bar = searchBar
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "search.bar must exist")
        bar.tap()
        // Clear any text left from a prior test in the shared-launch session.
        let clearButton = app.buttons["search.clearButton"].firstMatch
        if clearButton.waitForExistence(timeout: 1) {
            clearButton.tap()
        }
        bar.tap()
        bar.typeText(query)
        bar.typeText("\n")
    }

    // MARK: - WatchLater helpers

    /// Navigates to the Home tab and waits for at least one video card.
    private func firstHomeCard() throws -> XCUIElement {
        UITestHelpers.tapTab(named: "Home", in: app)
        guard let card = UITestHelpers.waitForVideoCards(in: app, timeout: 60) else {
            try captureAndSkip("No video cards on Home — network unavailable or home feed still loading", in: app)
        }
        return card
    }

    /// Long-presses `element` and returns the "Save to Watch Later" menu button, or nil.
    private func openContextMenuWatchLaterButton(on element: XCUIElement) -> XCUIElement? {
        element.press(forDuration: 1.0)
        let button = app.buttons["Save to Watch Later"].firstMatch
        guard button.waitForExistence(timeout: 5) else { return nil }
        return button
    }

    // MARK: - Tests (from SearchUITests)

    func testSearchBarAppearsOnSearchTab() {
        openSearch()
        XCTAssertTrue(
            searchBar.waitForExistence(timeout: 5),
            "search.bar must appear after tapping the Search tab")
        XCTAssertTrue(searchBar.isHittable, "search.bar must be hittable")
    }

    func testSearchTabOpensWithoutCrash() {
        openSearch()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(
            app.state, .runningForeground,
            "App should still be running after opening the Search tab")
    }

    func testTypingQueryShowsSuggestions() throws {
        openSearch()
        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        let clearButton = app.buttons["search.clearButton"].firstMatch
        if clearButton.waitForExistence(timeout: 1) { clearButton.tap() }
        bar.tap()
        bar.typeText("swift")

        // Use a type-agnostic predicate: SwiftUI List renders as UICollectionView on iOS 16+,
        // so app.tables[...] will not find it — search all element types by identifier instead.
        let suggestionsPredicate = NSPredicate(format: "identifier == 'search.suggestionsContainer'")
        let suggestions = app.descendants(matching: .any).matching(suggestionsPredicate).firstMatch
        guard suggestions.waitForExistence(timeout: 20) else {
            try captureAndSkip(
                "search.suggestionsContainer did not appear within 20 s — network may be unavailable", in: app)
        }
        XCTAssertGreaterThan(
            suggestions.cells.count, 0,
            "At least one suggestion should appear after typing 'swift'")
    }

    func testClearButtonEmptiesQuery() throws {
        openSearch()
        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        let existingClear = app.buttons["search.clearButton"].firstMatch
        if existingClear.waitForExistence(timeout: 1) { existingClear.tap() }
        bar.tap()
        bar.typeText("swift")
        XCTAssertEqual(
            bar.value as? String, "swift",
            "Search bar should contain the typed query before clearing")

        let clearButton = app.buttons["search.clearButton"]
        XCTAssertTrue(
            clearButton.waitForExistence(timeout: 3),
            "search.clearButton should appear when query is non-empty")
        clearButton.tap()
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertNotEqual(
            bar.value as? String, "swift",
            "Search bar value should change after tapping clear")
    }

    func testSearchReturnsVideoCards() throws {
        search(for: "swift programming")
        let results = app.scrollViews["search.results"]
        guard results.waitForExistence(timeout: 5) else {
            XCTFail("search.results container did not appear — network may be unavailable")
            return
        }
        guard let _ = UITestHelpers.waitForVideoCards(in: app, timeout: 20) else {
            XCTFail("No video cards appeared in search results within 20 s")
            return
        }
    }

    func testNoErrorAlertOnSearch() throws {
        search(for: "swift")
        Thread.sleep(forTimeInterval: 10)
        UITestHelpers.assertNoErrorAlert(in: app)
    }

    func testFilterSheetOpensAndCloses() throws {
        search(for: "swift")
        _ = UITestHelpers.waitForVideoCards(in: app, timeout: 20)

        let filterButton = app.buttons["search.filterButton"]
        guard filterButton.waitForExistence(timeout: 5) else {
            XCTFail("search.filterButton not found")
            return
        }
        filterButton.tap()

        let sheet = app.otherElements["search.filterSheet"]
        XCTAssertTrue(
            sheet.waitForExistence(timeout: 5),
            "search.filterSheet should appear after tapping the filter button")

        let cancelButton = app.buttons["Cancel"]
        XCTAssertTrue(cancelButton.waitForExistence(timeout: 3), "Cancel button must exist in filter sheet")
        cancelButton.tap()

        XCTAssertFalse(
            sheet.waitForExistence(timeout: 3),
            "search.filterSheet should be dismissed after tapping Cancel")
    }

    func testFilterSheetApplyCreatesActiveChip() throws {
        search(for: "swift")
        _ = UITestHelpers.waitForVideoCards(in: app, timeout: 20)

        let filterButton = app.buttons["search.filterButton"]
        guard filterButton.waitForExistence(timeout: 5) else {
            XCTFail("search.filterButton not found")
            return
        }
        filterButton.tap()

        let sheet = app.otherElements["search.filterSheet"]
        guard sheet.waitForExistence(timeout: 5) else {
            XCTFail("search.filterSheet did not appear")
            return
        }

        let thisWeekPredicate = NSPredicate(format: "label == 'This week' OR identifier == 'This week'")
        let thisWeekOption = app.descendants(matching: .any).matching(thisWeekPredicate).firstMatch
        let sheetForm = app.collectionViews.firstMatch
        UITestHelpers.scrollUntilVisible(thisWeekOption, in: sheetForm)
        XCTAssertTrue(
            thisWeekOption.waitForExistence(timeout: 5),
            "'This week' option must be visible in the Upload date picker")
        thisWeekOption.tap()

        let applyButton = app.buttons["Apply"]
        XCTAssertTrue(applyButton.waitForExistence(timeout: 3), "Apply button must exist in filter sheet")
        applyButton.tap()

        let chipPredicate = NSPredicate(format: "label == 'This week'")
        let chip = app.staticTexts.matching(chipPredicate).firstMatch
        XCTAssertTrue(
            chip.waitForExistence(timeout: 5),
            "An active filter chip labelled 'This week' should appear after applying the filter")
    }

    func testTappingResultOpensPlayer() throws {
        search(for: "swift programming")
        guard let firstCard = UITestHelpers.waitForVideoCards(in: app, timeout: 20) else {
            XCTFail("No video cards in search results — network may be unavailable")
            return
        }
        XCTAssertTrue(
            UITestHelpers.openPlayer(from: firstCard, in: app),
            "player.titleLabel should appear after tapping a search result")
    }

    func testSubmittedQueryAppearsInHistory() throws {
        search(for: "history test query")

        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        app.buttons["search.clearButton"].firstMatch.tap()

        let historyRow = app.buttons["search.history.history test query"]
        XCTAssertTrue(
            historyRow.waitForExistence(timeout: 5),
            "Submitted query should appear as a history row")
    }

    func testTappingHistoryRowTriggersSearch() throws {
        search(for: "history tap test")

        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        app.buttons["search.clearButton"].firstMatch.tap()

        let historyRow = app.buttons["search.history.history tap test"]
        guard historyRow.waitForExistence(timeout: 5) else {
            XCTFail("History row not found — previous search may not have persisted")
            return
        }
        historyRow.tap()

        let results = app.scrollViews["search.results"]
        XCTAssertTrue(
            results.waitForExistence(timeout: 10),
            "Tapping a history row should trigger the search and show results")
    }

    func testDeleteHistoryEntryRemovesRow() throws {
        search(for: "entry to delete")

        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        app.buttons["search.clearButton"].firstMatch.tap()

        let deleteButton = app.buttons["Remove entry to delete from history"]
        guard deleteButton.waitForExistence(timeout: 5) else {
            XCTFail("Delete button for history entry not found")
            return
        }
        deleteButton.tap()

        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertFalse(
            app.buttons["search.history.entry to delete"].exists,
            "History entry should be removed after tapping its delete button")
    }

    func testClearAllHistoryRemovesAllEntries() throws {
        search(for: "clear all test a")
        search(for: "clear all test b")

        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        app.buttons["search.clearButton"].firstMatch.tap()

        let clearAll = app.buttons["search.history.clearAll"]
        guard clearAll.waitForExistence(timeout: 5) else {
            XCTFail("Clear History button not found")
            return
        }
        clearAll.tap()

        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertFalse(
            app.buttons["search.history.clear all test a"].exists,
            "All history entries should be removed after Clear History")
        XCTAssertFalse(
            app.buttons["search.history.clear all test b"].exists,
            "All history entries should be removed after Clear History")
    }

    // MARK: - Tests (from WatchLaterContextMenuUITests)

    func testA_ContextMenuAppearsOnLongPress() throws {
        let card = try firstHomeCard()
        card.press(forDuration: 1.0)
        let shareItem = app.buttons["Share"].firstMatch
        XCTAssertTrue(
            shareItem.waitForExistence(timeout: 5),
            "Context menu 'Share' item should appear after long-pressing a video card")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap()
    }

    func testA_WatchLaterMenuItemVisibleWhenSignedIn() throws {
        let card = try firstHomeCard()
        guard let button = openContextMenuWatchLaterButton(on: card) else {
            try captureAndSkip("'Save to Watch Later' not shown — account may not be signed in", in: app)
        }
        XCTAssertTrue(
            button.exists,
            "'Save to Watch Later' context menu item must be visible for signed-in users")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap()
    }

    func testA_SaveToWatchLaterShowsSuccessAlertNotError() throws {
        let card = try firstHomeCard()
        guard let button = openContextMenuWatchLaterButton(on: card) else {
            try captureAndSkip("'Save to Watch Later' not shown — account may not be signed in", in: app)
        }
        button.tap()

        let anyAlert = app.alerts.firstMatch
        XCTAssertTrue(
            anyAlert.waitForExistence(timeout: 10),
            "An alert should appear after tapping 'Save to Watch Later'")

        let successAlert = app.alerts["Saved to Watch Later"].firstMatch
        let errorAlert = app.alerts["Could Not Save"].firstMatch

        XCTAssertFalse(
            errorAlert.exists,
            "Got 'Could Not Save' alert — endpoint returned an error. "
                + "Check that InnerTubeAPI+Social uses 'browse/edit_playlist' (slash), not 'browse_edit_playlist' (underscore)."
        )
        XCTAssertTrue(
            successAlert.exists,
            "'Saved to Watch Later' success alert must appear after a successful API call")

        successAlert.buttons["OK"].tap()
    }
}

// MARK: - Continue Watching row

extension HomeInteractionsUITests {

    func testContinueWatchingCardResumesAtSavedPosition() throws {
        try checkContinueWatchingResumes()
    }

    func testContinueWatchingWorksSignedOut() throws {
        relaunch(adding: "--uitesting-sign-out")
        try checkContinueWatchingResumes()
        XCTAssertTrue(app.buttons["Sign In"].firstMatch.exists, "Home must show the sign-in prompt below the row")
    }

    func testContinueWatchingRowStaysAfterPullToRefresh() throws {
        let watched = try watchVideoFromSearch(untilSecond: 8)
        let card = continueWatchingCard(watched.videoId)
        XCTAssertTrue(card.waitForExistence(timeout: 10), "The row must show the watched video")
        setFollowsChannel(true, of: card)
        app.terminate()
        app.launch()
        guard UITestHelpers.waitForVideoCards(in: app, timeout: 30) != nil else {
            try captureAndSkip("The followed channel gave no videos: the network is not available", in: app)
        }
        captureState("Continue Watching above the feed", in: app)

        let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 400)))
        XCTAssertTrue(card.waitForExistence(timeout: 10), "A refresh must not remove the card")
        XCTAssertTrue(card.isHittable, "The card must stay on screen after a refresh")
        captureState("Continue Watching after refresh", in: app)
        setFollowsChannel(false, of: card)
    }

    func testRemoveFromContinueWatchingRemovesCard() throws {
        let watched = try watchVideoFromSearch(untilSecond: 8)
        let card = continueWatchingCard(watched.videoId)
        XCTAssertTrue(card.waitForExistence(timeout: 10), "The row must show the watched video")
        card.press(forDuration: 1.0)
        let remove = app.buttons["Remove from Continue Watching"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "The context menu must have the Remove action")
        captureState("Continue Watching context menu", in: app)
        remove.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "Remove must take the card out of the row")
        captureState("Continue Watching after Remove", in: app)
    }

    func testContinueWatchingRowInLandscape() throws {
        let watched = try watchVideoFromSearch(untilSecond: 8)
        let card = continueWatchingCard(watched.videoId)
        XCTAssertTrue(card.waitForExistence(timeout: 10), "The row must show the watched video")
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        let isLandscape = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in window.frame.width > window.frame.height }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [isLandscape], timeout: 5), .completed, "Home must rotate")
        captureScreen("Continue Watching in landscape")
        XCTAssertTrue(app.buttons["chip.Home"].firstMatch.isHittable, "The chip bar must stay on screen in landscape")
        let cardAcceptsTaps = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == true"), object: card)
        XCTAssertEqual(
            XCTWaiter().wait(for: [cardAcceptsTaps], timeout: 5), .completed, "The card must be on screen in landscape")
        let signIn = app.buttons["Sign In"].firstMatch
        if signIn.exists {
            UITestHelpers.scrollUntilVisible(
                signIn, in: app.scrollViews.containing(.button, identifier: "Sign In").firstMatch)
            captureScreen("Sign-in prompt in landscape")
            XCTAssertTrue(signIn.isHittable, "The sign-in button must be reachable in landscape")
        }
    }

    func testCurrentQueueRowOpensQueueFromPlaylists() throws {
        // The app puts all the search results in the queue when the user opens one of them.
        let watched = try watchVideoFromSearch(untilSecond: 8)
        let chip = app.buttons["chip.Playlists"].firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "Home must have a Playlists chip")
        UITestHelpers.scrollChipIntoView(
            chip, in: app.descendants(matching: .any)["home.chipBar"].firstMatch, app: app)
        chip.tap()
        let row = app.descendants(matching: .any)["home.currentQueueRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "Playlists must show the Current Queue row")
        captureState("Current Queue row", in: app)
        row.tap()
        XCTAssertTrue(
            app.buttons["Clear Queue"].firstMatch.waitForExistence(timeout: 5), "The row must open the queue")
        XCTAssertTrue(
            app.descendants(matching: .any)["video.card.\(watched.videoId)"].firstMatch.waitForExistence(timeout: 5),
            "The queue must have the opened video")
        captureState("Current Queue", in: app)
        app.navigationBars.buttons.firstMatch.tap()
    }

    /// Gives signed-out Home a feed: Home shows the videos of the channels followed on the device.
    private func setFollowsChannel(_ follows: Bool, of card: XCUIElement) {
        card.press(forDuration: 1.0)
        app.buttons["Open Channel"].firstMatch.tap()
        let button = app.buttons.matching(NSPredicate(format: "label IN {'Follow', 'Unfollow'}")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20), "The channel page must have a Follow button")
        if (button.label == "Follow") == follows { button.tap() }
        let label = NSPredicate(format: "label == %@", follows ? "Unfollow" : "Follow")
        let changed = XCTNSPredicateExpectation(predicate: label, object: button)
        XCTAssertEqual(XCTWaiter().wait(for: [changed], timeout: 5), .completed, "The follow state must change")
        app.navigationBars.buttons.firstMatch.tap()
    }

    private func relaunch(adding argument: String) {
        let original = app.launchArguments
        addTeardownBlock { @MainActor [app] in
            app.terminate()
            app.launchArguments = original
            app.launch()
        }
        app.terminate()
        app.launchArguments.append(argument)
        app.launch()
    }

    private func captureScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Screenshot: \(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func checkContinueWatchingResumes() throws {
        let watched = try watchVideoFromSearch(untilSecond: 20)
        let row = app.scrollViews["feed.continueWatchingRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Home must show the Continue Watching row")
        let card = continueWatchingCard(watched.videoId)
        XCTAssertTrue(card.waitForExistence(timeout: 5), "The row must show the watched video")
        captureState("Continue Watching row", in: app)

        let reopenedAt = Date()
        XCTAssertTrue(UITestHelpers.openPlayer(from: card, in: app), "The card must open the player")
        let resumed = try XCTUnwrap(waitForPlayback(atLeast: 1), "The video must play again")
        let elapsed = Date().timeIntervalSince(reopenedAt)
        captureState("Resumed at \(resumed) s, saved near \(watched.position) s", in: app)
        XCTAssertGreaterThanOrEqual(resumed, watched.position - 2, "The video must resume at the saved position")
        XCTAssertLessThanOrEqual(
            Double(resumed), Double(watched.position) + elapsed + 15, "The video must not resume too far ahead")
        closePlayer()
    }

    private func continueWatchingCard(_ videoId: String) -> XCUIElement {
        // All parts of the card have this identifier. The thumbnail always reports that it is not hittable, and a
        // tap near the channel name opens the channel, so use the duration badge.
        app.staticTexts.matching(
            NSPredicate(
                format: "identifier == %@ AND label MATCHES '[0-9]+:[0-9]{2}:[0-9]{2}'",
                "feed.continueWatchingCard.\(videoId)")
        ).firstMatch
    }

    private func watchVideoFromSearch(untilSecond second: Int) throws -> (videoId: String, position: Int) {
        search(for: "swift programming tutorial")
        let longVideoBadge = app.staticTexts.matching(
            NSPredicate(format: "identifier BEGINSWITH 'video.card.' AND label MATCHES '[0-9]+:[0-9]{2}:[0-9]{2}'"))
        let result = longVideoBadge.firstMatch
        guard result.waitForExistence(timeout: 20) else {
            try captureAndSkip("No video in the search results: the network is not available", in: app)
        }
        let videoId = String(result.identifier.dropFirst("video.card.".count))
        XCTAssertTrue(UITestHelpers.openPlayer(from: result, in: app), "The search result must open the player")
        let position = try XCTUnwrap(waitForPlayback(atLeast: second), "The video must play for \(second) s")
        closePlayer()
        UITestHelpers.tapTab(named: "Home", in: app)
        selectHomeChip()
        return (videoId, position)
    }

    private func selectHomeChip() {
        let chip = app.buttons["chip.Home"].firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "Home must have a Home chip")
        guard !chip.isSelected else { return }
        UITestHelpers.scrollChipIntoView(
            chip, in: app.descendants(matching: .any)["home.chipBar"].firstMatch, app: app)
        chip.tap()
    }

    private func waitForPlayback(atLeast second: Int, timeout: TimeInterval = 90) -> Int? {
        let time = app.staticTexts["player.currentTimeLabel"].firstMatch
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if time.waitForExistence(timeout: 1) {
                // The controls hide by themselves, so the label can disappear before the read.
                if let label = try? time.snapshot().label, let current = seconds(from: label), current >= second {
                    return current
                }
            } else {
                app.descendants(matching: .any)["player.videoSurface"].firstMatch.tap()
            }
        }
        captureState("No playback", in: app)
        return nil
    }

    private func seconds(from label: String) -> Int? {
        let parts = label.split(separator: ":").map { Int($0) }
        guard !parts.isEmpty, !parts.contains(nil) else { return nil }
        return parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }

    private func closePlayer() {
        let back = app.buttons["player.backButton"].firstMatch
        if !back.waitForExistence(timeout: 1) {
            app.descendants(matching: .any)["player.videoSurface"].firstMatch.tap()
        }
        XCTAssertTrue(back.waitForExistence(timeout: 5), "The player must have a Back button")
        back.tap()
        let close = app.buttons["miniPlayer.closeButton"].firstMatch
        if close.waitForExistence(timeout: 3) { close.tap() }
    }
}

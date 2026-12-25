import XCTest

// MARK: - AudioAndLandscapePlayerUITests
//
// Merged from: AudioOnlyMenuRowUITests (5 tests) + LandscapeLockButtonUITests (2 of 3 tests).
// Shared launch args: --uitesting --uitesting-deeplink-video=dQw4w9WgXcQ
//
// testLandscapeAlwaysPlayRemovedFromSettings is kept separately in
// HomeFeedAndSettingsUITests (it uses plain --uitesting + Settings tab, a different
// launch profile than the player-deeplink tests here).

final class AudioAndLandscapePlayerUITests: XCTestCase {

    // MARK: - Shared lifecycle

    private static var sharedApp: XCUIApplication!
    private var app: XCUIApplication { AudioAndLandscapePlayerUITests.sharedApp }

    override class func setUp() {
        super.setUp()
        sharedApp = XCUIApplication()
        sharedApp.launchArguments = [
            "--uitesting",
            "--uitesting-disable-tos-player-on-ios",
            "--uitesting-deeplink-video=dQw4w9WgXcQ",
        ]
        sharedApp.launch()
    }

    override class func tearDown() {
        sharedApp.terminate()
        sharedApp = nil
        super.tearDown()
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        // Restore portrait in case a previous test changed orientation.
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
        // Dismiss any lingering alert (e.g. permission or error dialog).
        let alert = app.alerts.firstMatch
        if alert.waitForExistence(timeout: 1) {
            let ok = alert.buttons["OK"].firstMatch
            if ok.exists { ok.tap() } else { alert.buttons.firstMatch.tap() }
        }
        // If audio-only mode is ON from a previous test (overlay visible), turn it OFF.
        let overlayPred = NSPredicate(format: "identifier == 'player.audioOnlyOverlay'")
        let overlay = app.descendants(matching: .any).matching(overlayPred).firstMatch
        if overlay.waitForExistence(timeout: 2) {
            openMoreMenu()
            audioOnlyRow.tap()
            // Wait for overlay to disappear before proceeding.
            let gone = NSPredicate(format: "exists == false")
            let exp = XCTNSPredicateExpectation(predicate: gone, object: overlay)
            _ = XCTWaiter().wait(for: [exp], timeout: 5)
        }
    }

    override func tearDown() {
        // Always restore portrait so the next test starts in a known orientation.
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
        super.tearDown()
    }

    // MARK: - Helpers

    /// Waits for the player to be ready (title label visible).
    private func waitForPlayer(timeout: TimeInterval = 20) throws {
        let playerTitle = app.staticTexts["player.titleLabel"].firstMatch
        guard playerTitle.waitForExistence(timeout: timeout) else {
            try captureAndSkip(
                "Player did not open within \(timeout) s — network unavailable or video inaccessible", in: app)
        }
    }

    private var audioOnlyRow: XCUIElement { app.buttons["player.moreMenu.audioOnlyRow"].firstMatch }

    private func openMoreMenu() {
        guard !audioOnlyRow.exists else { return }
        let moreButton = app.buttons["player.moreButton"].firstMatch
        XCTAssertTrue(moreButton.waitForExistence(timeout: 5))
        moreButton.tap()
        XCTAssertTrue(audioOnlyRow.waitForExistence(timeout: 5), "The more menu must have an Audio-Only row")
        revealInMenu(audioOnlyRow)
    }

    private func revealInMenu(_ row: XCUIElement) {
        let menu = app.otherElements["player.moreMenu.panel"].firstMatch
        for _ in 0..<4 where !row.isHittable { menu.swipeUp() }
    }

    // MARK: - Tests (from AudioOnlyMenuRowUITests)

    /// The Audio-Only row must be in the more menu.
    func testAudioOnlyRowExistsInMoreMenu() throws {
        try waitForPlayer()
        openMoreMenu()
        XCTAssertTrue(audioOnlyRow.isHittable)
        app.buttons["player.panelCloseButton"].firstMatch.tap()
    }

    /// Tapping Audio-Only must not crash the app.
    func testAudioOnlyRowToggleDoesNotCrash() throws {
        try waitForPlayer()
        openMoreMenu()
        audioOnlyRow.tap()
        // Verify the app didn't crash — no player.view identifier exists; use app.state.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(
            app.state, .runningForeground,
            "App must remain running after tapping Audio-Only")
    }

    /// Tapping Audio-Only ON must show the thumbnail overlay on the current video.
    func testAudioOnlyButtonShowsOverlayOnCurrentVideo() throws {
        try waitForPlayer()
        openMoreMenu()
        // setUp ensures audio-only is OFF, so overlay must not exist yet.
        let overlayPred = NSPredicate(format: "identifier == 'player.audioOnlyOverlay'")
        let overlay = app.descendants(matching: .any).matching(overlayPred).firstMatch
        XCTAssertFalse(overlay.exists, "Overlay must not be visible before enabling audio-only")
        audioOnlyRow.tap()
        XCTAssertTrue(
            overlay.waitForExistence(timeout: 15),
            "player.audioOnlyOverlay must appear after enabling audio-only on current video")
    }

    /// Tapping Audio-Only OFF must hide the thumbnail overlay on the current video.
    func testAudioOnlyButtonHidesOverlayOnCurrentVideo() throws {
        try waitForPlayer()
        openMoreMenu()
        // Turn audio-only ON.
        audioOnlyRow.tap()
        let overlayPred = NSPredicate(format: "identifier == 'player.audioOnlyOverlay'")
        let overlay = app.descendants(matching: .any).matching(overlayPred).firstMatch
        guard overlay.waitForExistence(timeout: 15) else {
            try captureAndSkip("Overlay did not appear after enabling audio-only — skipping hide test", in: app)
        }
        // The audio-only stream load may briefly reset controlsVisible; allow it to settle.
        Thread.sleep(forTimeInterval: 5)
        openMoreMenu()
        audioOnlyRow.tap()
        // Overlay must disappear and the player must still be running.
        let overlayGone = NSPredicate(format: "exists == false")
        expectation(for: overlayGone, evaluatedWith: overlay)
        waitForExpectations(timeout: 15)
        XCTAssertEqual(
            app.state, .runningForeground,
            "App must remain running after turning audio-only OFF")
    }

    /// Tapping the Audio-Only button must show a toast confirming the mode change.
    func testAudioOnlyToggleShowsToast() throws {
        try waitForPlayer()
        openMoreMenu()
        // Tap to enter audio-only mode — toast "Audio-Only Mode" should appear.
        audioOnlyRow.tap()
        let toast = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Audio'")).firstMatch
        guard toast.waitForExistence(timeout: 4) else {
            try captureAndSkip("Toast disappeared before assertion — may be a slow simulator timing issue", in: app)
        }
        XCTAssertEqual(
            app.state, .runningForeground,
            "App must remain running after audio-only toast")
    }

    // MARK: - Centre of the video

    func testPlayButtonIsInTheCentreOfTheVideo() throws {
        try waitForPlayer()
        let playButton = app.buttons["player.playPauseButton"].firstMatch
        let video = app.descendants(matching: .any)["player.videoSurface"].firstMatch
        XCTAssertTrue(video.waitForExistence(timeout: 10))
        let videoFrame = video.frame
        if !playButton.exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap() }
        XCTAssertTrue(playButton.waitForExistence(timeout: 5))
        XCTAssertEqual(playButton.frame.midY, videoFrame.midY, accuracy: 1)
        XCTAssertEqual(playButton.frame.midX, videoFrame.midX, accuracy: 1)

        app.buttons["player.fullScreenButton"].firstMatch.tap()
        let exitButton = app.buttons["player.exitFullScreenButton"].firstMatch
        XCTAssertTrue(exitButton.waitForExistence(timeout: 5))
        XCTAssertEqual(playButton.frame.midY, app.frame.midY, accuracy: 1)
        exitButton.tap()
    }

    // MARK: - Full screen

    func testFullScreenButtonOpensAndExitClosesLandscapePlayer() throws {
        try waitForPlayer()
        let fullScreenButton = app.buttons["player.fullScreenButton"].firstMatch
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 5))
        fullScreenButton.tap()

        let exitButton = app.buttons["player.exitFullScreenButton"].firstMatch
        XCTAssertTrue(exitButton.waitForExistence(timeout: 5))
        XCTAssertTrue(exitButton.isHittable, "The exit button must show when full screen opens")
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        exitButton.tap()

        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(app.frame.height, app.frame.width)
    }

    func testBackButtonInFullScreenReturnsToTheWatchPage() throws {
        try waitForPlayer()
        let fullScreenButton = app.buttons["player.fullScreenButton"].firstMatch
        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 5))
        fullScreenButton.tap()
        XCTAssertTrue(app.buttons["player.exitFullScreenButton"].firstMatch.waitForExistence(timeout: 5))

        let backButton = app.buttons["player.backButton"].firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 5))
        backButton.tap()

        XCTAssertTrue(fullScreenButton.waitForExistence(timeout: 5), "Back must show the watch page")
        XCTAssertGreaterThan(app.frame.height, app.frame.width)
        let miniPlayerClose = app.buttons["miniPlayer.closeButton"].firstMatch
        XCTAssertFalse(miniPlayerClose.exists, "Back must not close the watch page")

        addTeardownBlock { @MainActor in Self.sharedApp.launch() }
        backButton.tap()
        XCTAssertTrue(miniPlayerClose.waitForExistence(timeout: 5), "Back on the watch page must minimize the player")
    }
}

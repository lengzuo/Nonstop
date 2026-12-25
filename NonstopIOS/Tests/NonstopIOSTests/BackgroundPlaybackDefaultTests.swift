import Foundation
import Testing

@testable import NonstopIOSCore

@Suite("Background playback is on by default (ADR-0012)")
struct BackgroundPlaybackDefaultTests {

    private func decode(_ json: String) throws -> AppSettings {
        try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
    }

    @Test("A fresh install has background playback on")
    func freshDefaultIsOn() {
        #expect(AppSettings().backgroundPlaybackEnabled)
        #expect(AppSettings().settingsVersion == AppSettings.currentSettingsVersion)
    }

    @Test("A fresh install plays in AVPlayer")
    func freshDefaultChoosesAVPlayer() {
        let settings = AppSettings()
        let engine = PlayerEngine.choose(
            .init(
                useTOSPlayerOnIOS: true, backgroundPlaybackEnabled: settings.backgroundPlaybackEnabled,
                audioOnlyMode: settings.audioOnlyMode))
        #expect(engine == .avPlayer)
    }

    @Test(
        "A store from before version 4 is turned on once, and its other settings stay",
        arguments: [#""settingsVersion": 3, "#, #""settingsVersion": 2, "#, #""settingsVersion": 1, "#, ""])
    func olderStoreIsTurnedOn(version: String) throws {
        let stored = try decode("{\(version)\"backgroundPlaybackEnabled\": false, \"playbackSpeed\": 1.5}")
        let migrated = stored.migrated()
        #expect(migrated.backgroundPlaybackEnabled)
        #expect(migrated.settingsVersion == AppSettings.currentSettingsVersion)
        #expect(migrated.playbackSpeed == 1.5)
    }

    @Test("A user who turns it off after the migration keeps it off")
    func laterChoiceIsKept() throws {
        var settings = try decode(#"{"settingsVersion": 3, "backgroundPlaybackEnabled": false}"#).migrated()
        settings.backgroundPlaybackEnabled = false
        let data = try JSONEncoder().encode(settings)
        let reloaded = try JSONDecoder().decode(AppSettings.self, from: data).migrated()
        #expect(reloaded.backgroundPlaybackEnabled == false)
    }
}

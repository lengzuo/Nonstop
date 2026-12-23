import Foundation
import Testing

@testable import NonstopIOSCore

@Suite("Background playback is off by default (ADR-0011)")
struct BackgroundPlaybackDefaultTests {

    private func decode(_ json: String) throws -> AppSettings {
        try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
    }

    @Test("A fresh install has background playback off")
    func freshDefaultIsOff() {
        #expect(AppSettings().backgroundPlaybackEnabled == false)
        #expect(AppSettings().settingsVersion == AppSettings.currentSettingsVersion)
    }

    @Test("A fresh install plays in the TOS player")
    func freshDefaultChoosesTOS() {
        let settings = AppSettings()
        let engine = PlayerEngine.choose(
            .init(
                useTOSPlayerOnIOS: true, backgroundPlaybackEnabled: settings.backgroundPlaybackEnabled,
                audioOnlyMode: settings.audioOnlyMode))
        #expect(engine == .tos)
    }

    @Test(
        "A store from before version 3 is turned off once, and its other settings stay",
        arguments: [#""settingsVersion": 2, "#, #""settingsVersion": 1, "#, ""])
    func olderStoreIsTurnedOff(version: String) throws {
        let stored = try decode("{\(version)\"backgroundPlaybackEnabled\": true, \"playbackSpeed\": 1.5}")
        let migrated = stored.migrated()
        #expect(migrated.backgroundPlaybackEnabled == false)
        #expect(migrated.settingsVersion == AppSettings.currentSettingsVersion)
        #expect(migrated.playbackSpeed == 1.5)
    }

    @Test("A user who turns it on after the migration keeps it on")
    func laterChoiceIsKept() throws {
        var settings = try decode(#"{"settingsVersion": 2, "backgroundPlaybackEnabled": true}"#).migrated()
        settings.backgroundPlaybackEnabled = true
        let data = try JSONEncoder().encode(settings)
        let reloaded = try JSONDecoder().decode(AppSettings.self, from: data).migrated()
        #expect(reloaded.backgroundPlaybackEnabled)
    }
}

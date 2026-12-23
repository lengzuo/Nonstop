# Settings

Settings holds the account entry, the player and feed options, SponsorBlock, the visible Home sections and the reset of all settings.

## Sub-features

- `settings-open` opens the Settings tab with its sections.
- `settings-sign-in-entry` shows the Sign In button for a signed-out account.
- `settings-hide-shorts` toggles Hide Shorts.
- `settings-visible-sections` opens the list of Home sections.
- `settings-sponsorblock` turns SponsorBlock on and shows its options.
- `settings-reset` shows a confirmation before the reset of all settings.

## How to get to it (user POV)

- Tap the `Settings` tab.

## Driving it with verify.sh

Preconditions:

- No network and no sign-in are necessary.
- Suites: `HomeFeedAndSettingsUITests` (starts with `--uitesting --uitesting-reset-settings`) and `SettingsUITests`.

- **Open.** Run `V test NonstopUITests/HomeFeedAndSettingsUITests/testSettingsTabOpens` and `.../testPlayerSectionVisible`.
- **Sign-in entry.** Run `V test NonstopUITests/SettingsUITests/testSignInButtonVisibleWhenSignedOut`. `settings.signInButton` exists.
- **Hide Shorts.** Tap `settings.hideShortsToggle`. Run `V test NonstopUITests/HomeFeedAndSettingsUITests/testHideShortsToggleToggles`.
- **Visible sections.** Tap `settings.visibleSectionsLink`. Run `V test NonstopUITests/HomeFeedAndSettingsUITests/testVisibleSectionsNavigationLinkOpens`.
- **SponsorBlock.** Tap `settings.sponsorBlockToggle`. Run `V test NonstopUITests/HomeFeedAndSettingsUITests/testSponsorBlockToggleEnablesSection`.
- **Reset.** Tap `settings.resetAllButton`. Run `V test NonstopUITests/HomeFeedAndSettingsUITests/testResetAllSettingsShowsConfirmation`.
- **Look at Settings.** Run `V launch --uitesting --uitesting-initial-tab=settings`, then `V shot settings`.

## Gotchas

- None of the Settings tests ran at generation.
- `testSignInButtonVisibleWhenSignedOut` starts the app with `--uitesting-sign-out`. That argument clears the session of that process only. The Keychain keeps the sign-in for the next start.
- `--uitesting-reset-settings` changes stored settings of the simulator app. The owner sees default settings after the run.
- To prove that a setting persists, change it, start the app again without `--uitesting-reset-settings`, and read it a second time.

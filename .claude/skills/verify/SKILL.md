---
name: verify
description: Start the Nonstop iOS app in the iPhone simulator, operate it as a user does through XCUITest journeys, and save screenshots, logs and result bundles as proof. Use it to prove that a change to the app works, to reproduce a bug end to end, or to check a screen after a UI change. Not for unit tests, the tvOS app or a physical iPhone.
---

# Verify Nonstop in the simulator

Nonstop is a native SwiftUI YouTube client. The surface is the iOS app in the iPhone simulator. This skill does not cover the tvOS app, Mac Catalyst, the extensions or a physical iPhone.

One helper does all steps: `.claude/skills/verify/verify.sh`. Run it from any directory in the repository. It reads the simulator name and the build folder from the `justfile` (`NONSTOP_SIM`, `NONSTOP_DERIVED_DATA`), so they have one definition.

Read `features/README.md` before a journey. It lists the user features and the recipe for each.

## Launch

```bash
.claude/skills/verify/verify.sh launch --uitesting
```

The command builds a signed simulator app, boots the simulator if necessary, installs the app and starts it. It takes approximately 40 seconds after a small change and some minutes after a clean build. Each argument after `launch` goes to the app as a launch argument.

The app is ready when the command prints a line that starts with `ready:`. The line quotes the `load complete` message of the Home view model:

- `source=Optional(...) videos=N` with N more than 0: Home shows videos.
- `source=nil videos=0`: the account is signed out and follows no channel. Home shows the `Sign in to see your feed` prompt. Search, Settings and the player still operate.

With `--uitesting-initial-tab=` for a different tab, Home does not load at start. The line is then `ready: the tab bar is on screen`.

If no `ready:` line comes in 60 seconds, the command fails. Run `logs` and `shot stuck`, then `cleanup`.

The last line, `run: <folder>`, is the run folder. All evidence goes there.

Launch arguments that the app reads (each needs `--uitesting` also):

- `--uitesting`: no splash, test seams on.
- `--uitesting-initial-tab=search|library|settings`: start on that tab.
- `--uitesting-reset-settings`: default settings. This also signs the user out of the TOS player session.
- `--uitesting-sign-out`: show the signed-out UI for this process only. The Keychain keeps the sign-in.
- `--uitesting-signed-in`: treat the session as signed in without credentials. Home then loads the recommended or popular feed.
- `--uitesting-inject-recommended-ids=<id,id>`: fill the Recommended chip with these video IDs, no network.
- `--uitesting-deeplink-video=<videoId>`: open this video at start.
- `--uitesting-enable-tos-player-on-ios` / `--uitesting-disable-tos-player-on-ios`: select the web player or the AVPlayer path.
- `--uitesting-show-controls`: keep the player controls on screen.

Find the others with `grep -rn '"--uitesting' NonstopIOS/Sources`.

## Doctor

```bash
.claude/skills/verify/verify.sh doctor
```

Run it first, and each time a result looks wrong. It changes nothing. Each line starts with `ok`, `WARN` or `FAIL`:

- `simulator`: the device with the `justfile` name, and if it is booted.
- `build`: the built app and its time. `WARN` if a Swift source is newer than the build.
- `app`: `WARN` if the installed app is not the current build.
- `process`: the process ID of the app, if it runs.
- `home`: the last `load complete` line of the last 15 minutes. It shows the sign-in state.
- `lock`: `WARN` with the run folder if a run holds the simulator.
- `xcodebuild`: `FAIL` if another build or test uses the workspace. Do not continue then.
- `commit`: the commit and the count of changed files.

A `WARN` on `build` or `app` goes away after `launch`. The exit code is 1 only for a `FAIL`.

## Drive

The harness is XCUITest. `simctl` cannot tap or type, so each user action goes through a UI test.

Run an existing journey:

```bash
.claude/skills/verify/verify.sh test NonstopUITests/HomeInteractionsUITests/testSearchReturnsVideoCards
```

You can give more than one test ID, or a full suite (`NonstopUITests/HomeInteractionsUITests`). The test starts its own app process with its own launch arguments, so it replaces the process that `launch` started. The command prints each test result and exits with the `xcodebuild` status. `launch` is not necessary before `test`.

Add a journey for behaviour that has no test:

1. Find the suite of the feature in `features/`.
2. Add a `func test...()` method to that suite file in `NonstopApp/UITests/`.
3. Use the handles below and the helpers in `NonstopApp/UITests/UITestHelpers.swift` (`tapTab`, `waitForVideoCards`, `openPlayer`, `scrollUntilVisible`).
4. Run it with `verify.sh test`.

Do not add a new file to `NonstopApp/UITests/`. The folder is not synchronized, a new file needs Xcode, and a hook blocks edits to `project.pbxproj`.

Stable handles (accessibility identifiers, from `AccessibilityID` and the views):

- Tabs: `app.tabBars.buttons["Home"|"Search"|"Library"|"Settings"]`, or `tab.home`, `tab.search`, `tab.library`, `tab.settings`.
- Home: `home.chipBar`, chips `chip.<title>` (for example `chip.Recommended`), `home.sectionFeed`, `home.sectionContainer`, `feed.loadingMore`, `feed.noMoreVideos`, `feed.loadMoreFailed`, `feed.retryLoadMore`, `feed.subscribeHint`.
- Cards: `video.card.<videoId>`, `shorts.card.<videoId>`.
- Search: `search.bar`, `search.clearButton`, `search.filterButton`, `search.filterSheet`, `search.results`, `search.suggestionsContainer`, `search.history.clearAll`.
- Player (AVPlayer path): `player.titleLabel`, `player.backButton`, `player.moreButton`, `player.videoSurface`, `player.errorBanner`. Web player: `tosPlayer.backButton`, `tosPlayer.moreButton`, `tosPlayer.videoSurface`, `tosPlayer.moreMenu.panel`.
- Mini player: `miniPlayer.closeButton`. Shorts: `shorts.backButton`, `shorts.indexLabel`, `shorts.errorBanner`.
- Library: `library.sectionPicker`, `library.chipBar`. Settings: `settings.signInButton`, `settings.hideShortsToggle`, `settings.resetAllButton`, `settings.visibleSectionsLink`.

Submit text with `element.typeText("\n")`. Do not tap a key of the software keyboard: it is absent when the Simulator has a hardware keyboard connected.

To look at a screen without a journey, start the app with `launch` and the arguments that get you there, then use `shot`.

## Evidence

Each run has one folder, `$HOME/DevTemp/nonstop/verify/runs/<UTC time>-<pid>` (root from `NONSTOP_VERIFY_DIR` if set). It holds:

- `commit`, `worktree-status`, `launch-arguments`: what was built and how it started.
- `shots/NN-<name>.png`: from `verify.sh shot <name>`. Read each one and examine the UI closely.
- `logs/app-<time>.log`: from `verify.sh logs`. It holds the app log since the run started, without the `Auth` and `Credentials` categories.
- `logs/build.log`, `logs/test-N.log`: full `xcodebuild` output.
- `test-N.xcresult`, `test-N-attachments/` (screenshots and the UI hierarchy of each failure, indexed by `manifest.json`), `test-N-diagnostics/`.

Proof standards:

- Operate the real user path: a tap on a tab, a chip, a card or a button. A launch argument that injects data or opens a screen is a precondition, not proof of the path it skips. Say so in the report.
- Show the action and the state that results. For a journey that is the test log plus a screenshot or the attachments.
- Check the side effect also: the `InnerTube` log line for a network call, the `Home` or `Browse` log line for a feed load, a second view of a stored setting after a new start.
- The feeds are live YouTube data. Assert structure (cards exist, no duplicate IDs, the footer state), not titles or counts.
- A skipped test is not a pass. Report the skip reason and the unmet precondition.
- The Simulator cannot decode VP9 or AV1 and cannot run PiP. Prove stream selection from the log, not decoding.

## Cleanup

```bash
.claude/skills/verify/verify.sh cleanup
```

It stops the app only if the process is the one that `launch` started. It shuts the simulator down only if this run booted it. It releases the lock. It does not delete the run folder: the evidence stays there, and the command prints the path. Run it after each run, and after each failed attempt.

## Isolation

One simulator holds one copy of the app, and its sign-in. Two runs cannot share it. `launch` and `test` take a lock at `$HOME/DevTemp/nonstop/verify/lock` and stop if a different run holds it. If the lock belongs to a run of yours that ended, run `cleanup`. Do not start a second simulator for a parallel run: the build Mac stalls with more than 3 simulator copies.

`launch` replaces the app process and the installed build on the simulator. The app data and the sign-in stay.

## Sign-in

An agent cannot sign in. Sign-in is a device code that the owner enters at youtube.com/activate. If a journey needs a signed-in account (Home subscriptions, Library, History, the web player), check the `home` line of `doctor`. If the account is signed out, report the journey as blocked by that precondition. Do not replace it with `--uitesting-signed-in` and call it verified: that argument sets a flag and gives no account data.

# Handoff: watch page and "Night shift" redesign

Date: 2026-12-14. Branch: `feat/watch-page` (base `master`). Nothing is committed.

Read this file first in a new session. It gives the state, the decisions, the open items, and the team workflow.

## 1. Goal

1. The video plays at the top of a watch page. The user browses related videos below it.
2. The app uses the "Night shift" design system (option C).
3. The owner does not take part in the implementation. The team stops only at the items in section 6.

## 2. Decisions that are final

| Topic | Decision |
|---|---|
| Watch page | Player at the top, related list below, no comments section |
| List content | Queue first, then related videos. Shorts are not shown. |
| Player scope | TOS player and AVPlayer fallback |
| Drag down | Player becomes the mini bar |
| Rotation | Landscape shows full-screen video |
| iPad | Same layout as iPhone |
| Title tap | Opens the description sheet, only when a description exists |
| Related list | Loads more on scroll. Data comes from the `/next` endpoint, with the title search as fallback. |
| Design system | Option C, "Night shift": true black, green accent `#3DDC84` |
| Fonts | Bricolage Grotesque (headings), DM Sans (text), DM Mono (code) |
| Portrait controls | All Nonstop controls are in a strip below the video, never on the player |
| Process rule | Read the Apple and YouTube rules before a design or plan is proposed |

Design canvases (private to the owner):
- Redesign options with tokens: https://claude.ai/artifact/2sXxiJDHUUW6rf7ocniXU3
- Dynamic Island states: https://claude.ai/artifact/8ircsGVfn2mbRmUma2nDor
- Watch page sketches: https://claude.ai/artifact/TvXrcdnbNJ4pXUg5QFxDbU

## 3. Night shift tokens

Source of truth in code: `NonstopIOS/Sources/NonstopIOS/AppTheme.swift`.

| Token | Value |
|---|---|
| background | `#000000` |
| surface | `#121413` |
| raised | `#1E2220` |
| text | `#F1F3F1` |
| text secondary | `#A9AEAA` |
| text muted | `#8B918C` |
| border | `#262A28` |
| accent / text on accent | `#3DDC84` / `#04210F` |
| danger | `#FF7B7B` |
| spacing 1 to 12 | 4, 8, 12, 16, 24, 32, 40, 48, 56, 64, 80, 96 |
| radius | 8, 12, 20, 28 |
| container max-width | 672 |
| type scale (size/line-height) | h1 39/44, h2 31/36, h3 25/32, h4 20/28, body 16/24, small 13/20, code 13/20 |

All text colors pass WCAG AA (4.5:1) on background, surface and raised. A script calculated the ratios.

## 4. State of the code

### Built and seen in the simulator (iPhone 17, signed out)

- Watch page for the TOS player: 16:9 player below the status bar, control strip, info block, related list.
- Related videos from `/next` (20 items and a continuation token in the log).
- Night shift colors and spacing on the watch page.
- Empty state "No related videos".

### Built, not verified by interaction

- Scroll-to-load-more (the second page was checked only with a raw request).
- Row tap, strip buttons, More menu item "Lock landscape", description sheet.
- Drag down to the mini bar (seen once in the app log, not repeated).
- AVPlayer watch page. Playback failed in the signed-out simulator: "Stream URLs require decryption".
- Like, Dislike, Save (they need a signed-in account).
- Rotation, iPad, small devices such as iPhone SE.

### Files

New: `AppTheme.swift`, `AccessibilityID.swift`, `PlayerFeatures/RelatedVideosPager.swift`, `ViewModels/PlaybackViewModel+RelatedPaging.swift`, `Views/Player/WatchPageView.swift`, `Views/Player/TOSWatchPage.swift`, `Views/Player/StandardWatchPage.swift`, `NonstopIOSCore/WatchPageContent.swift`, `NonstopIOSCore/RelatedVideosPaging.swift`, `Tests/NonstopIOSTests/WatchPageContentTests.swift`.

Changed: `Views/RootView.swift`, `Views/ViewHelpers.swift`, `Views/Player/TOSPlayerView.swift`, `Views/Player/TOSPlayerViewModel.swift`, `Views/Player/TOSPlayerViewModel+Navigation.swift`, `Views/Player/TOSSwipeNavigationOverlay.swift`, `ViewModels/PlaybackViewModel.swift`, `ViewModels/PlaybackViewModel+Loading.swift`, `NonstopIOSCore/InnerTubeAPI+Social.swift`, `NonstopIOSCore/InnerTubeAPI+VideoRenderers.swift`, `NonstopIOSCore/InnerTubeModels.swift`.

### The owner's own uncommitted work: do not change, do not commit

`AGENTS.md`, `CLAUDE.md`, `NonstopApp/Nonstop TV/NonstopTVApp.swift`, `NonstopApp/NonstopApp.xcodeproj/project.pbxproj`, `NonstopApp/Sources/AppEntry.swift`, the deleted `NonstopIOS/Sources/NonstopIOS/NonstopApp.swift`, `AppServicesModifier.swift`. Check `PlayerRouter.swift` with `git diff` before you touch it: its origin is not known.

### Known problems of the environment

- `just build` ends with a bundle identifier error (app `com.pehban.nonstop`, extensions `com.void.smarttube.app.*`). The cause is the owner's `project.pbxproj` change. Swift compiles.
- `swift test` does not build (see AGENTS.md). The unit tests in `WatchPageContentTests.swift` were never run.
- No tool can touch the Simulator: Screen Recording permission is not granted. Do not work around this.

### How to build and look

```bash
xcodebuild build -workspace Nonstop.xcworkspace -scheme Nonstop \
  -destination "platform=iOS Simulator,name=iPhone 17" \
  -derivedDataPath $HOME/DevTemp/nonstop/derived-data/xcode CODE_SIGNING_ALLOWED=NO -quiet 2>&1 \
  | grep "error:" | grep -v "Embedded binary"
```

Install a copy of the built `.app` without its `PlugIns` folder, then launch:

```bash
xcrun simctl launch "iPhone 17" com.pehban.nonstop --uitesting --uitesting-deeplink-video=aqz-KE-bpKQ
xcrun simctl io "iPhone 17" screenshot <file>.png
```

Add `--uitesting-disable-tos-player-on-ios` for the AVPlayer path. Logs: `xcrun simctl spawn "iPhone 17" log show --last 2m --predicate 'subsystem == "com.pehban.nonstop"'`.

## 5. Work items, in order

| ID | Item | Depends on |
|---|---|---|
| W1 | Commit the current work in small Conventional Commits | Owner gate G1 |
| W2 | Bundle the three fonts; point `AppTheme.Typography` to them; keep Dynamic Type | Owner gate G2 |
| W3 | Apply Night shift to the Home screen: edge-to-edge thumbnails, chips, mini bar, tab bar | none |
| W4 | Apply Night shift to the shared `VideoCardView`; fix the dim view-count text to pass AA | none |
| W5 | Apply the theme to Search, Library, Settings; decide dark-only at the app root | W3 |
| W6 | Segment bar: playback progress with sponsor segments in green, on the watch page and thumbnails | W4 |
| W7 | Landscape: remove Nonstop overlays from the TOS player or record why they stay | Owner gate G3 |
| W8 | AVPlayer watch page: give it the same control strip and theme | none |
| W9 | Unit tests for `parseRelatedVideos`, `parseRelatedContinuation` and `RelatedVideosPager` with fakes | none |
| W10 | UI test for the watch page (the owner must add the file to the Xcode target) | Owner gate G4 |
| W11 | Dynamic Island Live Activity for playback | Owner gate G3 |
| W12 | Translations for the new strings in `Localizable.xcstrings` | W3 to W8 |

## 6. Owner gates: the only reasons to stop

The team must not do these without a clear "yes" from the owner in chat. The team finishes all other work first, then lists the gates in one message.

| Gate | Question | State |
|---|---|---|
| G1 | Commit on `feat/watch-page`? Push? Open a pull request? | Asked 4 times, no answer |
| G2 | Download the three font families from Google Fonts into the project? | Asked, no answer |
| G3 | Accept the YouTube policy risk? The policy guide forbids background play, and "Required Minimum Functionality" forbids elements in front of the embedded player. The island (W11) needs background play. | Open |
| G4 | Add the UI test file to the Xcode target (only the owner can, a hook blocks `project.pbxproj`) | Open |

Compliance facts already checked (do not check again, cite them):
- Live Activity: maximum 8 hours; height above 160 points can be truncated; no network; data 4 KB maximum; buttons need App Intents; compact content fits a 28-point circle; no custom island background.
- The full Apple Human Interface Guidelines page for Live Activities was not read (the page did not load). Read it before W11.

## 7. Team workflow

One leader runs a pipeline per work item. A work item passes all stages before the next item of the same file set starts.

```mermaid
flowchart TD
    L[Leader: pick next item, write brief] --> R[Readers x2: map code, read rules]
    R --> P{Leader: plan ok and no owner gate?}
    P -- gate --> Q[Park item, record gate]
    P -- ok --> B[Builder: implement one item]
    B --> C[Checks: format, lint, build]
    C -- fail --> B
    C -- pass --> V1[Reviewer A: correctness]
    C -- pass --> V2[Reviewer B: guidelines and design tokens]
    V1 --> F{Findings?}
    V2 --> F
    F -- yes --> B2[Fresh builder: fix findings] --> C
    F -- no --> X[Verifier: run in simulator, screenshot, logs]
    X -- defect --> B2
    X -- pass --> D[Leader: record evidence, next item]
    D --> L
    Q --> L
```

### Roles

| Role | Count | Does | Must not |
|---|---|---|---|
| Leader | 1 | Orders items, writes briefs, owns the decision log, merges results, reports | Write feature code; ask the owner anything outside section 6 |
| Reader | 2 per item | One maps the code paths and callers. One reads the Apple or YouTube rule that applies. Each returns file paths with line numbers, not file dumps. | Edit files |
| Builder | 1 per item | Implements one item in the files the brief names | Touch the owner's files; edit `project.pbxproj`; commit |
| Reviewer | 2 per item | A: bugs, concurrency, regressions in the other players. B: AGENTS.md rules, token use, accessibility. Each gets the diff, not the builder's conclusion. | Fix code |
| Verifier | 1 per item | Builds, installs, launches, takes screenshots, reads logs, compares with the canvas | Declare "pass" without a screenshot or log line |

### Rules of the graph

1. **One writer per file.** Two builders run in parallel only when their file sets do not overlap. W3, W8 and W9 can run in parallel. W4 must finish before W6.
2. **Maximum 3 simulator clones** at one time (16 GB machine). Thus maximum 3 verifiers in parallel.
3. **Fix loop limit.** After 3 failed loops on one item, the leader parks the item and writes the cause.
4. **Fresh agent per fix round.** Give it the original brief, the findings and the diff.
5. **Evidence per item.** The leader records: the check output, the reviewers' verdicts, the screenshot path, and what was not verified.
6. **No silent scope change.** A defect found outside the item becomes a new row in section 5.
7. **End of run.** One report: items done with evidence, items parked with cause, open owner gates.

### Builder guidelines (put these in each builder brief)

The builder reads `AGENTS.md` and `.claude/rules/swift.md` first. The main rules:

- Swift 6 strict concurrency. View models are `@MainActor @Observable`. No `ObservableObject`, `@Published`, Combine, `DispatchQueue` or completion handlers in new code.
- `NonstopIOSCore` stays Foundation-only.
- One definition per constant. Colors, spacing, radius and text styles come from `AppTheme`. Accessibility identifiers come from `AccessibilityID`. SF Symbols come from `AppSymbol`.
- Wrap UIKit-only API in `#if os(iOS)`. Never nest `NavigationStack`s.
- Never edit `project.pbxproj`. Do not add branches to `PlaybackViewModel+Fallback.swift`.
- A change to one player (TOS, AVPlayer, Shorts) usually needs the same change in the others. Check all three.
- No code comments, except a constraint that the code cannot show.
- Logging with `os.Logger`, never `print`.
- User-visible strings use `Text("…", bundle: .module)`.
- Touch targets are 44 points minimum. Text contrast is 4.5:1 minimum.
- No Nonstop view in front of the YouTube embedded player in portrait.
- Tests: Swift Testing, no `Task.sleep`, no live network, fakes at protocol seams.
- Before hand-back: `swift-format lint --strict` and SwiftLint with the baseline are clean on the changed files, and the build compiles.
- Do not commit or push.

### How to start the team in a new session

Send this message:

> Read `docs/plans/2026-12-14-night-shift-handoff.md`. Use a workflow to run the team in section 7 on the work items in section 5. Do not ask me anything except the owner gates in section 6. Give me one report at the end.

The words "use a workflow" permit multi-agent orchestration. The default size limit is about 10 agents for each workflow, so the leader runs one or two work items for each workflow run.

## 8. Status on 2026-12-15

Nothing is committed. All work is in the tree on `feat/watch-page`.

| Item | State | Evidence or cause |
|---|---|---|
| W3, W4 | Done | Home, cards, tab bar, mini player in Night shift; screenshots seen |
| W5 | Done | Search, Library, Settings, Channel seen on screen; other screens by code only |
| W6 | Done | Segment bar on the watch page, seen with injected segments; thumbnails show progress only |
| W8 | Done | Shared portrait control strip for both players; sheets for the pickers |
| W9 | Done | Related list paging with retry; real title and channel after a deep link |
| W12 | Done | 30 keys added or filled in 15 languages, machine-made, not reviewed by a native speaker |
| W1 | Parked | Gate G1 |
| W2 | Parked | Gate G2 |
| W7, W11 | Parked | Gate G3 |
| W10 | Parked | Gate G4 |

Checks at the end: iOS build and tvOS build (generic simulator) pass; `swift-format lint --strict` clean on 83 changed Swift files except 2 lines in `AppSettings.swift` that are the same at `HEAD`; SwiftLint 1111 violations against 1156 at `HEAD`; 83 unit tests in 13 suites pass through `xcodebuild test -scheme NonstopIOS-Package`.

Not verified: UI tests (no signed-in simulator; `build-for-testing` stops on `import UITestHelpers` in `HomeShortsUITests.swift`, a committed file), AVPlayer playback in strip mode, taps (Skip, sheets, load more), large Dynamic Type, small phone, iPad, rotation, Catalyst, tvOS screens, signed-in states, VoiceOver.

New rows found outside the items:

- The app shows English in every language: no `Info.plist` under `NonstopApp/` has `CFBundleLocalizations` and the app bundle has no `.lproj` folder. Same at `HEAD`. The correction turns on 15 languages, one right-to-left, that nobody has seen on screen.
- Sponsor green `#00D400` against accent `#3DDC84` is 1.13:1. The played part of a sponsor segment differs only by the fill height.
- `AppEntry.swift:497` builds a deep-link video with the ID as title (owner file). The watch page hides it until the metadata loads.
- `AppEntry.swift:178` still tints the macOS Settings scene with the stored accent color; its picker is gone.
- About 10 UI tests tap the screen centre to show the AVPlayer controls; in strip mode they must tap `player.videoSurface`. `TOSPlayerIOSUITests.swift:523` expects the landscape lock on the overlay in portrait.
- The channel name on video cards is a tap target of about 20 pt with no VoiceOver action.
- tvOS-only blocks in `SignInView`, `SettingsView`, `LibraryView` still use the old style.
- `CurrentQueueStore.swift:75` keeps SwiftUI in `NonstopIOSCore`.
- `PlayerView+StripSheets.swift` uses `UIScreen.main` and has a `Task.sleep` hook for one UI-test launch argument.
- SponsorBlock fetch logic exists three times, once for each player.
- The SponsorBlock database licence was not read (both pages returned 404). A credit line is in Settings.
- Several older Settings strings have no `bundle: .module`.

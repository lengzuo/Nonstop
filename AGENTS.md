# Nonstop — agent guide

Native Swift/SwiftUI YouTube client for iOS/iPadOS (17+), macOS Catalyst (14+) and tvOS (17+).
Package `NonstopIOS/` (targets `NonstopIOSCore` = Foundation-only models/API/stores,
`NonstopIOS` = SwiftUI views, view models, services) + Xcode project `NonstopApp/`
(iOS+Catalyst app, tvOS app, Share/Safari extensions, Download widget, UI-test targets).
Architecture map: docs/architecture.md · Glossary: CONTEXT.md · Decisions: docs/adr/ · Docs index: docs/README.md
`docs/modernization/**` and `tasks/**` live in the private repo, not in this checkout. Workstream IDs (WS1–WS8) refer to that plan.

## Current focus
- The focus is the iPhone and iPad app. Apple TV (tvOS) is on hold since 2026-12-29, until the maintainer says otherwise.
- Do not build, test or change the tvOS app. Do not run `just build-tvos`, and do not list it as a step that remains.
- Shared code still contains tvOS branches (`#if os(tvOS)`). Leave them as they are, and do not remove them.
- If a change to shared code can affect tvOS, say in the pull request that tvOS was not checked.

## Commands (always via `just`; run `just` to list)
- `just ci` — secrets check + doc links + format check + lint + unit tests. Run before every commit.
- `just build` / `just build-tvos` — simulator builds, no signing needed.
- `just run-sim` — signed simulator build, installed and started. Use it for manual sign-in tests.
- `just test-unit` / `just test-unit-filter <Name>` — Swift Testing package tests (no simulator).
- `just test-ui-legacy` — all UI tests (needs signed-in simulator; 3 workers max, see docs/how-to/run-tests.md).
- `just test-ui-one NonstopUITests/<Suite>/<testMethod>` — one UI test. Override the simulator with `just sim="<name>" <recipe>`.
- `just test-smoke` / `just test-ui` need the `Smoke` / `Live` test plans, which do not exist yet (only `Nonstop.xctestplan`).
- Do not run tests with `mcp_xcode_*` tools.
- `just format` — swift-format in place. `just lint` — SwiftLint against the committed baseline.

## Architecture in brief
- App targets depend on the package; `NonstopIOS` depends on `NonstopIOSCore`; never the reverse.
- `PlayerRouter.open` is the one playback entry. `PlayerEngine.choose` picks the AVPlayer path (`PlaybackViewModel.load` → `exhaustiveRetry` cascade) or the TOS player (WKWebView IFrame). With default settings iOS uses AVPlayer, because background playback is on (ADR-0010, ADR-0012). iOS uses the TOS player when background playback and audio-only mode are off, or when AVPlayer cannot start that video.
- AVPlayer, TOS and Shorts embed players each wire watch history and Now Playing separately. A change to one usually needs the same change in the others. TOS and Shorts share SponsorBlock in `EmbedSponsorBlockPlayer`; AVPlayer uses `SponsorBlockSkipManager`.
- Share Extension, Siri Shortcuts, Safari Extension and the URL scheme all set `browseViewModel.deepLinkedVideo`. The Safari Extension re-implements `YouTubeLinkHandler.videoID` in JavaScript; keep both in sync.

## Rules that differ from defaults
- Swift 6 strict concurrency everywhere. View models are `@MainActor @Observable`. No `ObservableObject`, `@Published`, Combine, `DispatchQueue`, completion handlers in new code.
- `NonstopIOSCore` must stay Foundation-only (no SwiftUI/UIKit/AVFoundation/WebKit). Put platform code in `NonstopIOS`.
- One definition per constant/identifier/threshold. Accessibility identifiers come from `AccessibilityID`; SF Symbols from `AppSymbol`; playback timeouts from `PlaybackTuning`.
- Wrap UIKit-only API in `#if os(iOS)`; provide AppKit/tvOS branches. Never nest `NavigationStack`s.
- Never hand-edit `project.pbxproj` (a hook blocks it). New Swift files under synchronized folders are picked up automatically; UI-test files must be added in Xcode.
- Tests: Swift Testing for unit tests; no `Task.sleep`, no live network, fakes at protocol seams. UI tests use `AccessibilityID` and `waitForExistence`, never `sleep`.
- Logging via `os.Logger` (subsystem `appSubsystem`), never `print`.
- Commits: Conventional Commits with the task ID, e.g. `fix(player): … (#312)`. Install the check: `ln -s ../../scripts/hooks/commit-msg.sh .git/hooks/commit-msg`.

## What enforces the rules
SwiftLint custom rules are in `.swiftlint.yml`. The message of each rule names the type to use. `just lint` fails on each new violation. If a rule is wrong for one line, disable it on that line and give the reason. Never add these rules to the baseline.

| Rule | Enforced by |
|---|---|
| Build a view model once: `@LazyState`, not `@State` or `State(initialValue:)` | `view_model_in_state` |
| Observe notifications in a view model through `NotificationObservers` | `notification_sequence_in_view_model` |
| Compile a regex or formatter once: `TextPattern`, `SharedParsers`, `Date.formatted` | `formatter_or_regex_outside_shared_parsers` |
| Do not make a `URLSession` for one request | `throwaway_url_session` |
| Add the sign-in token only in `InnerTubeAPI` and `AuthService` | `hand_built_sign_in_header` |
| Prefetch in lists only through `prefetchWhileVisible` | `prefetch_in_list_view` |
| Apply the hide settings only through `FeedFilter` | `hide_setting_filter_in_view` |
| Log through `os.Logger` with `appSubsystem` | `print_in_sources`, `literal_log_subsystem` |
| Post Darwin signals through `DarwinSignal` | `raw_darwin_notification` |
| Take browser user agents from `BrowserUserAgent` or `InnerTubeClients` | `literal_browser_user_agent` |
| Send each InnerTube request through `InnerTubeEndpoint` | `InnerTubeRequestTests` checks the URL and headers |
| Do not read `currentTime` in a large view body; use a small child view | Review only |

## Gotchas
- Fresh clone: copy `NonstopApp/Config/Secrets.xcconfig.example` to `Secrets.xcconfig` before `just build`. It is gitignored.
- An app from `just build` has no entitlements, so each Keychain write fails with `-34018` and the sign-in is lost at restart. Use `just run-sim`.
- `NonstopIOSCore` is not Foundation-only yet: a few files import SwiftUI, AVFoundation, JavaScriptCore, ActivityKit and Network. Do not add more.
- The Simulator cannot decode VP9/AV1 and cannot run PiP; assert stream *selection* in tests, not decoding.
- WKWebView `evaluateJavaScript` has no user activation: PiP/fullscreen cannot be triggered from Swift.
- Authenticated InnerTube calls use the TVHTML5 client on youtubei.googleapis.com with a Bearer token and no API key; the WEB client rejects Bearer tokens. Never call `/oauth2/v3/userinfo` for account info (the TV OAuth client isn't Data-API-v3-enabled) — use `account/accounts` with the TVHTML5 context instead.
- The 16 GB build Mac stalls with > 3 parallel simulator clones; `just` hardcodes 3.
- Playback fallback code (`PlaybackViewModel+Fallback.swift`) is under active decomposition (WS4). Do not add branches there; add a `StreamSource`.
- Unit tests run in series (`--no-parallel`), because some of them share state. `swift test` without that flag can crash.

## Where things are
- Playback: docs/architecture.md#playback · Tests how-to: docs/how-to/run-tests.md · Device logs: docs/how-to/device-logs.md
- Release: docs/how-to/release.md · Localization: docs/how-to/localization.md

## Claude Code specifics
- This file must stay at 200 lines or less.
- Hooks in `.claude/settings.json` block edits to `project.pbxproj` and format Swift files after each edit.
- `.claude/rules/swift.md` copies the rules of this file for Swift files. Update both together.
- `.claude/skills/verify/` starts the iOS app in the simulator, runs UI test journeys and saves proof. Use it to prove a change; keep its feature map (`features/`) current.
- If installed: for concurrency questions load the `swift-concurrency` skill; for architecture work load `improve-codebase-architecture`.
- Machine-specific settings go in environment variables, not in this file: `NONSTOP_SIM`, `NONSTOP_TV_SIM`, `NONSTOP_DERIVED_DATA` (see the `justfile`).

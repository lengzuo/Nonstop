# Architecture overview

> How to update this doc: regenerate the module table's line counts with `just metrics`;
> update the target list whenever WS8 changes `Package.swift` targets. This doc describes
> the system as it is, not the target state — see `docs/modernization/PLAN.md` for that.

## Containers

```mermaid
graph TD
    subgraph Apps["App targets (NonstopApp/)"]
        iOS["iOS + Catalyst app<br/>(iPhone/iPad/Mac)"]
        TV["tvOS app"]
        Share["Share Extension"]
        Safari["Safari Web Extension"]
        Widget["Download Widget"]
    end
    subgraph Pkg["NonstopIOS/ (Swift Package)"]
        UI["NonstopIOS<br/>Views, ViewModels, Services"]
        Core["NonstopIOSCore<br/>Models, InnerTube API, Stores, Decision engines"]
    end
    subgraph Ext["External systems"]
        InnerTube["InnerTube endpoints<br/>(youtubei.googleapis.com, www.youtube.com)"]
        SponsorBlock["SponsorBlock / DeArrow APIs"]
        iCloudKVS["iCloud Key-Value Store"]
        WebPlayer["WKWebView-hosted YouTube pages<br/>(TOS player, BotGuard, N-descrambling)"]
    end

    iOS --> UI
    TV --> UI
    Share --> Core
    Safari -.->|"re-implements YouTubeLinkHandler.videoID in JS"| Core
    Widget --> Core
    UI --> Core
    Core --> InnerTube
    Core --> SponsorBlock
    Core --> iCloudKVS
    UI --> WebPlayer
    WebPlayer --> InnerTube
```

Dependency direction: `NonstopIOSCore` must never import `NonstopIOS`, SwiftUI, UIKit, AVFoundation, or WebKit (declared in `Package.swift`, **not currently enforced** — see `docs/modernization/AUDIT.md` §2.1). App targets depend on the package; the package never depends on an app target.

## Modules

| Module / area | Directory | Owner workstream | Notes |
|---|---|---|---|
| `NonstopIOSCore` | `NonstopIOS/Sources/NonstopIOSCore/` | WS6 (core hardening), WS3 (tests) | Should be Foundation-only; currently imports SwiftUI/AVFoundation/JavaScriptCore/ActivityKit/Network too |
| `NonstopIOS` (views/view models/services) | `NonstopIOS/Sources/NonstopIOS/` | WS7 (UI/composition), WS4/WS5 (player) | |
| Playback (`PlaybackViewModel` + AVPlayer path) | `NonstopIOS/Sources/NonstopIOS/ViewModels/PlaybackViewModel*.swift` | WS4 (seams/pipeline), WS5 (session) | The critical path — see below |
| TOS player (WKWebView embed) | `NonstopIOS/Sources/NonstopIOS/Views/Player/TOSPlayer*.swift` | WS5 | Used on iOS when background playback and audio-only mode are off, or when AVPlayer cannot start a video (ADR-0010, ADR-0012) |
| Shorts embed player | `NonstopIOS/Sources/NonstopIOS/Views/Player/ShortsEmbed*.swift` | WS5 | |
| Stream resolution (JS extractors, descramblers) | `NonstopIOS/Sources/NonstopIOS/Services/YouTube*.swift`, `BotGuardWebViewRunner.swift` | WS4 | New `StreamResolver` target planned (WS8) |
| App targets, composition roots | `NonstopApp/Sources/`, `NonstopApp/Nonstop TV/` | WS7, WS1 | |
| Tests | `NonstopIOS/Tests/`, `NonstopApp/UITests/` | WS3 | |
| Tooling / CI | repo root, `.github/`, `scripts/`, `justfile` | WS1 | |
| Docs / tasks | `docs/**`, `tasks/**` | WS2 | |

Full file-ownership-during-parallel-work table: `docs/modernization/PLAN.md` §4 (private repo, pending WS2-T2.6).

## Playback

The pipeline as it exists today (**legacy cascade** — pre-WS4; WS4 replaces the ordered-branch cascade with a `StreamSource`/`ResolutionPipeline` strangler fig, see `docs/modernization/workstreams/WS4-playback-seams-and-pipeline.md`):

1. A tap reaches `PlayerRouter.open` (`PlayerRouter.swift:41-48`) — the one clean routing seam in the whole subsystem.
2. `PlayerRouter` picks one of two branches:
   - **TOS branch** (on iOS, when background playback and audio-only mode are off, or when AVPlayer fails): `TOSPlayerViewModel` drives a WKWebView-hosted YouTube IFrame player.
   - **AVPlayer branch**: `PlayerStateStore` → `PlayerView.onAppear` → `PlaybackViewModel.load` → `loadAsync` → a primary iOS-client HLS attempt → `exhaustiveRetry` if that fails.
3. `exhaustiveRetry` (`PlaybackViewModel+Fallback.swift:88-528`, ~440 lines) tries stream methods in a hand-written, ordered cascade — roughly 20 branches across 13 named stream methods (`StreamMethodProbeSupport.knownMethods`) plus 6 unnamed ones (proxy-HLS, DASH composition, muxed itag-18, yt-dlp-style, n-descrambled, embed). One race of three paths runs concurrently; the 7-InnerTube-client list is written twice in different shapes (a `TaskGroup` and a serial loop) that must be kept in sync by hand.
4. Whichever path succeeds calls into the repeated-six-times `.readyToPlay` bookkeeping ritual (duration refresh, seek restore, load audio tracks, clear loading state, record timing) — one of the concrete duplication problems WS4 targets first.

The start position has one owner. `resolveStartPosition` (`PlaybackViewModel+StartPosition.swift`) reads it before the first source is tried, and `markItemReady` applies it to the item that becomes ready, so each new source must call `markItemReady`. `WatchtimeTracker` saves no progress until then. The TOS player does the same with `confirmStartPosition`.

Three players — AVPlayer, TOS, Shorts embed — each independently wire watch-history and Now Playing rather than sharing one interface (TOS and Shorts share SponsorBlock in `EmbedSponsorBlockPlayer`); WS5 introduces `PlaybackSession` to unify them once WS4's seams exist.

Full evidence and line numbers: `docs/modernization/AUDIT.md` §2.2.

## Deep links

Four entry adapters converge on one point:

- Share Extension → `YouTubeLinkHandler.videoID`
- Siri Shortcuts
- Safari Web Extension (re-implements `YouTubeLinkHandler.videoID` in JavaScript, kept in sync by hand with a policing test — a duplication WS6 should resolve)
- Custom URL scheme

All four set `browseViewModel.deepLinkedVideo`, which `AppEntry`/`BrowseView` observes to open the player. There is no router; navigation state (`selectedVideo`, `selectedPlaylist`, `channelDestination`, `showSignIn`) is re-declared per-view in 6-7 places (WS7-T7.x introduces `AppRouter`).

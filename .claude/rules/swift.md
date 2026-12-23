---
paths: ["**/*.swift"]
---

<!-- synced with AGENTS.md rev 2 -->

- Swift 6 strict concurrency everywhere. View models are `@MainActor @Observable`. No `ObservableObject`, `@Published`, Combine, `DispatchQueue`, completion handlers in new code.
- `NonstopIOSCore` must stay Foundation-only (no SwiftUI/UIKit/AVFoundation/WebKit). Put platform code in `NonstopIOS`.
- One definition per constant/identifier/threshold. Accessibility identifiers come from `AccessibilityID`; SF Symbols from `AppSymbol`; playback timeouts from `PlaybackTuning`.
- Wrap UIKit-only API in `#if os(iOS)`; provide AppKit/tvOS branches. Never nest `NavigationStack`s.
- Never hand-edit `project.pbxproj` (a hook blocks it).
- Tests: Swift Testing for unit tests; no `Task.sleep`, no live network, fakes at protocol seams. UI tests use `AccessibilityID` and `waitForExistence`, never `sleep`.
- Logging via `os.Logger` (subsystem `appSubsystem`), never `print`.
- `just lint` enforces the table "What enforces the rules" in AGENTS.md. The message of each rule names the type to use, for example `@LazyState`, `NotificationObservers`, `TextPattern`, `FeedFilter`, `DarwinSignal`.
- Do not read `currentTime` in a large view body. Use a small child view.

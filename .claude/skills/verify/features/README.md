# Nonstop verification map

This folder is the maintained source for the verification of the user features of Nonstop on iOS. Read this index before a run, then use the feature file as the recipe.

## Baseline preconditions

- The simulator with the `justfile` name (`iPhone 17` by default) exists.
- `.claude/skills/verify/verify.sh doctor` shows no `FAIL` line.
- The Mac has a network connection. All feeds and the search are live YouTube data.
- Know the sign-in state before you start: the `home` line of `doctor` shows `source=nil videos=0` for a signed-out account.
- Do not operate a simulator that a different run holds (`lock` line of `doctor`).

## Driving conventions

- `V` in the feature files means `.claude/skills/verify/verify.sh`.
- Each user action is an XCUITest. Run it with `V test <id>`. The test starts its own app process.
- Use accessibility identifiers, not coordinates or text of live content.
- Each command is literal. Keep test IDs and launch arguments unchanged.
- A test that changes a setting restores it. A new journey must do the same.
- Run `V cleanup` at the end. It does not remove evidence.

## Proof and skip reporting

- Save the test result (`logs/test-N.log`), a screenshot or the failure attachments, and `V logs` for the network side.
- Record the feature ID and the entry point with each artifact.
- A skipped test is not a pass. Report the skip text and the unmet precondition.
- Do not report an entry point as verified through a different path. A launch argument that opens a screen does not prove the taps that open it.
- If a journey fails, report the failure with its evidence. Do not weaken the journey.

## Feature entry contract

Each feature file starts with an H1 title and one paragraph. Then it has these four H2 sections in this order: `Sub-features`, `How to get to it (user POV)`, `Driving it with verify.sh`, `Gotchas`.

## Features

- [Search](./search.md): query, suggestions, results, filters, history. Operates signed out.
- [Home feed](./home-feed.md): chips, the video grid, paging and the end-of-feed footer, the Shorts row.
- [Video player](./player.md): open a video, controls, mini player, close.
- [Library](./library.md): History, Subscriptions and playlists of the account. Needs sign-in.
- [Settings](./settings.md): toggles, visible sections, reset, sign-in entry.

Not mapped yet: the Shorts player, downloads, the Share and Safari extensions, Siri Shortcuts, the tvOS app.

# Library

Library shows the History, the Subscriptions and the playlists of the signed-in account. The user selects a segment, scrolls to load more, and opens a video.

## Sub-features

- `library-history` shows the watch history and loads more on scroll.
- `library-subscriptions` shows the subscription feed and loads more on scroll.
- `library-open-video` opens a video from a segment.
- `library-scroll-restore` keeps the scroll position after playback.

## How to get to it (user POV)

- Tap the `Library` tab.
- Select a segment in `library.sectionPicker`.

## Driving it with verify.sh

Preconditions:

- Network connection and a signed-in simulator. See Sign-in in `SKILL.md`.
- Suite: `NonstopUITests/LibraryUITests`. It starts the app with `--uitesting --uitesting-disable-tos-player-on-ios`.

- **History.** Run `V test NonstopUITests/LibraryUITests/testHistorySegmentShowsFeed` and `.../testHistoryScrollLoadsMore`.
- **Subscriptions.** Run `V test NonstopUITests/LibraryUITests/testSubscriptionsSegmentShowsFeed` and `.../testSubscriptionsScrollLoadsMore`.
- **Open video.** Run `V test NonstopUITests/LibraryUITests/testTappingVideoFromHistoryOpensPlayer` and `.../testTappingVideoFromSubscriptionsOpensPlayer`.
- **Scroll position.** Run `V test NonstopUITests/LibraryUITests/testHistoryScrollRestorationAfterPlayback`.
- **Proof.** Run `V logs` and use the `Browse` and `InnerTube` categories. Authenticated calls show `auth=yes`.

## Gotchas

- None of the Library tests ran at generation. The simulator was signed out.
- Signed out, these tests skip through `captureAndSkip`. A skip is not a pass.
- A new account has an empty History and no subscriptions. Report that as an unmet precondition.
- Authenticated calls use the TVHTML5 client. A `401` or `403` in the log points to an expired token, not to a UI fault.

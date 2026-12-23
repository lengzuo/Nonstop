# Video player

A tap on a video card opens the player. iOS has two players: the web player (WKWebView IFrame, the default) and the AVPlayer path. The user can show the controls, pause, seek, open the more menu, go back to a mini player, and close it.

## Sub-features

- `player-open` opens a video from a card and shows its title.
- `player-controls` shows the controls on a tap and toggles play and pause.
- `player-back-mini` goes back to the mini player, which stays above the tab bar on each tab.
- `player-mini-close` closes the mini player and stops playback.
- `player-more-menu` opens the more menu (speed, captions, audio track, sleep timer).
- `player-web` plays in the web player and stops when the user closes it.

## How to get to it (user POV)

- Tap a `video.card.<id>` on Home, Search, Library or a channel page.
- Tap the mini player to open the full player again.
- Open `nonstop://video/<id>` or share a YouTube link to Nonstop.

## Driving it with verify.sh

Preconditions:

- Network connection.
- AVPlayer path suites start the app with `--uitesting --uitesting-disable-tos-player-on-ios`: `PlayerAndMiniPlayerUITests`, `PlayerControlsUITests`.
- Web player suite: `TOSPlayerIOSUITests`. It needs a signed-in YouTube session in the simulator. Without one, YouTube returns `player-config-error` (153) approximately 5 seconds after the load.

- **Open and controls.** Run `V test NonstopUITests/PlayerAndMiniPlayerUITests/testControlsAppearOnTap` and `.../testPlayPauseToggles`. `player.titleLabel` exists and the controls respond.
- **Back to mini player.** Tap `player.backButton`. Run `V test NonstopUITests/PlayerAndMiniPlayerUITests/testMiniPlayerAppearsAfterBackButton` and `.../testMiniPlayerDoesNotOverlapTabBar`.
- **Mini player on each tab.** Run `V test NonstopUITests/PlayerAndMiniPlayerUITests/testMiniPlayerPersistsAcrossTabNavigation`.
- **Close.** Tap `miniPlayer.closeButton`. Run `V test NonstopUITests/PlayerAndMiniPlayerUITests/testMiniPlayerCloseStopsPlayback`.
- **Web player.** Run `V test NonstopUITests/TOSPlayerIOSUITests/testTOSPlayerIOSSmoke` and `.../testTOSPlayerIOSStopsOnClose`.
- **Look at a video.** Run `V launch --uitesting --uitesting-deeplink-video=<videoId> --uitesting-show-controls`, then `V shot player`. This is a precondition path, not proof of the card tap.
- **Proof.** Run `V logs`. Use the `PlayerRouter` category for the player choice and the `TOSPlayer` or `InnerTube` category for the load. `player.errorBanner` must not exist.

## Gotchas

- None of the player tests ran at generation.
- The Simulator cannot decode VP9 or AV1 and cannot run PiP. Assert stream selection from the log.
- The three players (AVPlayer, web, Shorts embed) connect SponsorBlock, watch history and Now Playing separately. Verify a change in each player that it touches.
- `evaluateJavaScript` has no user activation, so a test cannot start PiP or fullscreen of the web view from Swift.
- `--uitesting-reset-settings` signs the web player session out. Do not add it to a web player journey.
- A test can leave the player open. Each suite closes the player and the mini player in `setUp`. Keep that in a new suite method.

# Home feed

Home shows a chip bar and a grid of videos. Signed in, Home shows the subscription feed, or the recommended feed, or popular videos if the first two are empty. The user scrolls to load one more page, and a footer shows the state of the feed.

## Sub-features

- `home-load` shows video cards after start, with no duplicate card.
- `home-signed-out` shows `Sign in to see your feed` when the account is signed out and follows no channel.
- `home-chips` changes the section with a chip (`Recommended`, `Subscriptions`, `History`, `Shorts`).
- `home-paging` loads one more page when the user gets to the end, and shows `feed.loadingMore`, then `feed.noMoreVideos` or `feed.loadMoreFailed` with `feed.retryLoadMore`.
- `home-subscribe-hint` shows `feed.subscribeHint` when a signed-in account has no subscription video.
- `home-shorts-row` shows a row of Shorts that scrolls sideways.
- `home-continue-watching` shows `feed.continueWatchingRow` with the unfinished videos of the last 30 days, signed in or signed out. A card opens the player at the saved position.
- `home-open-video` opens a card in the player.

## How to get to it (user POV)

- Start the app. Home is the first tab.
- Tap the `Home` tab from a different tab.
- Tap a chip in `home.chipBar`.
- Pull down on the grid to refresh.

## Driving it with verify.sh

Preconditions:

- Network connection.
- `home-load`, `home-paging` and `home-subscribe-hint` on real data need a signed-in simulator. See Sign-in in `SKILL.md`.
- Suites: `HomeFeedAndSettingsUITests`, `RecommendedChipUITests`, `HomeShortsUITests` in `NonstopApp/UITests/`.

- **Look at Home.** Run `V launch --uitesting`, then `V shot home`. The `ready:` line gives the source and the video count.
- **Load.** Run `V test NonstopUITests/HomeFeedAndSettingsUITests/test_InitialHomeLoad_NoDuplicateCards`. Each `video.card.<id>` occurs one time.
- **Paging.** Scroll to the end of the grid. Run `V test NonstopUITests/HomeFeedAndSettingsUITests/test_AfterPagination_NoDuplicateCards`. More cards exist after the scroll and no ID repeats.
- **Titles.** Run `V test NonstopUITests/HomeFeedAndSettingsUITests/test_AllCards_HaveNonEmptyTitles`.
- **Recommended chip.** Tap `chip.Recommended`. Run `V test NonstopUITests/RecommendedChipUITests`. The suite injects video IDs with `--uitesting-inject-recommended-ids=`, so it proves the chip, the grid and the tap, not the network feed.
- **Recommended signed out.** Run `V test NonstopUITests/RecommendedChipUITests/testRecommendedLoadMoreWhenNotSignedIn`.
- **Shorts row.** Run `V test NonstopUITests/HomeShortsUITests/test_HomeTab_ShortsRowVisible`. The suite uses `--uitesting-signed-in`.
- **Continue Watching.** Run `V test NonstopUITests/HomeInteractionsUITests/testContinueWatchingCardResumesAtSavedPosition`. The test plays a video from Search, closes it and resumes it from the card. The other `testContinueWatching...` methods and `testRemoveFromContinueWatchingRemovesCard` cover signed out, refresh, landscape and Remove.
- **Current Queue row.** Run `V test NonstopUITests/HomeInteractionsUITests/testCurrentQueueRowOpensQueueFromPlaylists`. It also operates signed out.
- **Proof.** Run `V logs`. The `Home` category has `fetchFirstPage <source>: videos=N` and `load complete: source=... hasMore=...`. The `InnerTube` category has `parseVideoGroup ... nextPage=yes|no`.

## Gotchas

- None of the Home tests ran at generation. The Home view model changed in commit cc55358 (one grid, no section rows). A test that expects the old rows can fail for that reason. Read the failure before you call it a regression.
- The simulator was signed out at generation, so `home-load` on a real account is not verified.
- `--uitesting-signed-in` sets a flag only. Home then shows recommended or popular videos, never the subscriptions of an account.
- The footer states have no journey yet. Add test methods to `HomeFeedAndSettingsUITests` for `feed.noMoreVideos`, `feed.loadMoreFailed` and `feed.subscribeHint`.
- `home-continue-watching`: the thumbnail of a card always reports "not hittable". A tap near the channel name opens the channel. Use the duration badge, as `HomeInteractionsUITests` does.
- A sideways swipe on the Shorts row must not change the chip. Assert the selected chip after the swipe.
- Feeds are live data. Assert structure, not content.

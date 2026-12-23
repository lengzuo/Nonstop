# Search

Search lets a user type a query, see suggestions, submit, see video cards, filter the results, and reuse or delete past queries.

## Sub-features

- `search-open` opens the Search tab and shows the search bar.
- `search-suggest` shows suggestions while the user types.
- `search-results` shows video cards for a submitted query.
- `search-open-result` opens a result in the player.
- `search-filter` opens the filter sheet and applies a filter chip.
- `search-history` lists submitted queries, runs one again, deletes one, clears all.

## How to get to it (user POV)

- Tap the `Search` tab in the tab bar.
- Open `nonstop://search?q=<text>` from Shortcuts or Spotlight.

## Driving it with verify.sh

Preconditions:

- Network connection. No sign-in is necessary.
- Suite: `NonstopUITests/HomeInteractionsUITests` in `NonstopApp/UITests/HomeInteractionsUITests.swift`. It starts the app with `--uitesting --uitesting-disable-tos-player-on-ios`.

- **Open.** Tap the Search tab. Run `V test NonstopUITests/HomeInteractionsUITests/testSearchBarAppearsOnSearchTab`. `search.bar` exists.
- **Suggestions.** Type in `search.bar`. Run `V test NonstopUITests/HomeInteractionsUITests/testTypingQueryShowsSuggestions`. `search.suggestionsContainer` shows rows.
- **Results.** Type `swift programming` and press Return. Run `V test NonstopUITests/HomeInteractionsUITests/testSearchReturnsVideoCards`. One or more `video.card.<id>` elements exist in `search.results`.
- **Open result.** Tap the first card. Run `V test NonstopUITests/HomeInteractionsUITests/testTappingResultOpensPlayer`. `player.titleLabel` appears.
- **Filter.** Tap `search.filterButton`. Run `V test NonstopUITests/HomeInteractionsUITests/testFilterSheetOpensAndCloses` and `.../testFilterSheetApplyCreatesActiveChip`. `search.filterSheet` opens, and an active chip appears after Apply.
- **History.** Run `V test NonstopUITests/HomeInteractionsUITests/testSubmittedQueryAppearsInHistory`, `.../testTappingHistoryRowTriggersSearch`, `.../testDeleteHistoryEntryRemovesRow`, `.../testClearAllHistoryRemovesAllEntries`.
- **Proof.** Run `V logs`. The log has `POST /search [WEB]` and `/search HTTP 200` in the `InnerTube` category. The attachments of the test hold the screenshots.

## Gotchas

- `testSearchReturnsVideoCards` passed at generation (2026-12-23, commit cc55358 plus the Return-key change).
- `testTappingResultOpensPlayer` failed two times of two at generation: `not hittable: Image ... identifier: 'video.card.<id>'` for the first result. The results were on screen. The first card image reported a frame 134 points high that starts above `search.results`. The cause is not known. Until it is fixed, `search-open-result` is not verified.
- `simctl openurl` with a `nonstop://` URL shows the system prompt `Open in "Nonstop"?`. Nothing outside a UI test can tap it, so the URL entry is not driven by this skill.
- The software keyboard is absent when the Simulator has a hardware keyboard. Submit with `typeText("\n")`.
- Results are live data. Do not assert on a title or a count.
- The history tests change stored history. They run in one shared app session, in alphabetical order.

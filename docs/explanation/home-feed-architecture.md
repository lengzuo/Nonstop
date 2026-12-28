> status: unverified — moved from private repo agent-notes, not re-audited (2026-09-11)

# NonstopIOS Home Feed & Shorts Architecture

## Key Files
- **Core**: [NonstopIOSCore/InnerTubeAPI.swift](../../NonstopIOS/Sources/NonstopIOSCore/InnerTubeAPI.swift) - API layer & parsing
- **Core Models**: [NonstopIOSCore/VideoGroup.swift](../../NonstopIOS/Sources/NonstopIOSCore/VideoGroup.swift), [NonstopIOSCore/Video.swift](../../NonstopIOS/Sources/NonstopIOSCore/Video.swift)
- **ViewModels**: [HomeViewModel.swift](../../NonstopIOS/Sources/NonstopIOSCore/HomeViewModel.swift), [BrowseViewModel.swift](../../NonstopIOS/Sources/NonstopIOSCore/BrowseViewModel.swift)
- **Views**: [HomeView.swift](../../NonstopIOS/Sources/NonstopIOS/Views/Home/HomeView.swift), [BrowseView.swift](../../NonstopIOS/Sources/NonstopIOS/Views/Browse/BrowseView.swift), [VideoCardView.swift](../../NonstopIOS/Sources/NonstopIOS/Views/Browse/VideoCardView.swift)

## Data Models

### Video Model
```swift
public struct Video: Identifiable, Hashable, Codable, Sendable {
    public let id: String                     // videoId
    public var isShort: Bool                  // ← KEY: Shorts flag
    public var isLive: Bool
    public var isUpcoming: Bool
    public var duration: TimeInterval?
    // + title, channelTitle, channelId, thumbnail, badges, viewCount, publishedAt, etc.
}
```

### VideoGroup Model
```swift
public struct VideoGroup: Identifiable, Sendable {
    public var title: String?
    public var videos: [Video]
    public var nextPageToken: String?
    public var action: Action              // append/replace/remove/prepend
    public var layout: Layout              // ← KEY: .row (horizontal shelf) or .grid
}
```

### BrowseSection Model
```swift
public struct BrowseSection {
    public enum SectionType: String {
        case home, subscriptions, history, playlists, channels
        case shorts, music, gaming, news, live, sports, settings
    }
}
```

## API Endpoints & Browse IDs

### Home Feed Fetching
- **Endpoint**: `POST /youtubei/v1/browse`
- **Browse ID**: `"FEwhat_to_watch"` (personal recommendations when authenticated)
- **Authentication**: Uses TVHTML5 client on `youtubei.googleapis.com` when auth present, WEB client on `www.youtube.com` when unauthenticated
- **Returns**: Multi-shelf layout via `fetchHomeRows()` → `[VideoGroup]` with `layout: .row`

### Key Methods in InnerTubeAPI
- `fetchHome(continuationToken)` - Single VideoGroup (flat parse)
- `fetchHomeRows(continuationToken)` - **[VideoGroup]** - Multiple horizontal shelves
- `fetchShorts()` - Browse ID: `"FEshorts"` 
- `fetchSubscriptions()` - Browse ID: `"FEsubscriptions"`
- `fetchHistory()` - Browse ID: `"FEhistory"`
- `fetchMusic()` - Browse ID: `"FEmusic_home"`
- `fetchGaming()` - Browse ID: `"FEgaming"`
- `fetchLive()` - Browse ID: `"FElive_home"`
- `fetchSports()` - Browse ID: `"FEsportsau"`

## Shorts vs Regular Video Detection

### In Parsing (InnerTubeAPI)
1. **reelItemRenderer** → always `isShort: true`
   - Parsed by `parseReelItemRenderer()`
   - Used in Shorts feeds

2. **TVHTML5 tileRenderer** → checks `style == "TILE_STYLE_YTLR_SHORTS"`
   - Parsed by `parseTileRenderer()`
   - Used in history/subs feeds (Android-style TVHTML5 responses)

3. **WEB videoRenderer** → checks `navigationEndpoint.reelWatchEndpoint != nil`
   - Parsed by `parseVideoRenderer()`
   - Regular videos have `watchEndpoint`, shorts have `reelWatchEndpoint`

### Logging
```swift
let shortsCount = videos.filter { $0.isShort }.count
tubeLog.notice("parseVideoGroup '...' → N videos (M regular, K shorts), nextPage=...")
```

## Home Feed Architecture

### HomeViewModel (`NonstopIOS/Sources/NonstopIOSCore/HomeViewModel.swift`)
The Home chip shows **one feed**. `fetchFirstPage` tries the sources in this order and keeps the first one that has a video for the grid:

1. `.subscriptions`: `api.fetchSubscriptions()`. Signed out, the locally followed channels (`LocalSubscriptionFeedService`) and no other source.
2. `.recommended`: `api.fetchHome()`.
3. `.popular`: `api.search(query: "popular")`.

`source` records the choice. When the source is not `.subscriptions`, `showsSubscribeHint` is true and the view shows "Subscribe to channels to fill Home".

**State**: `videos` (the feed in server order), `source`, `isLoading`, `isLoadingMore`, `hasMorePages`, `didFailLoadingMore`, and `shortsVideos` (a `#shorts` search for the Shorts row).

### ContinueWatchingViewModel (`NonstopIOS/Sources/NonstopIOSCore/ContinueWatchingViewModel.swift`)
The "Continue Watching" row at the top of Home. It uses on-device data only, so it also shows when the user is signed out, and a feed refresh does not change it.

- `LocalWatchHistoryStore` gives the videos and their order. `VideoStateStore` gives the positions. A video needs both.
- Shorts, live streams and finished videos are not in the row. The maximum is `maxItems`.
- A video that the user did not watch for `maxAge` (30 days) is not in the row. Its position stays, so it still resumes from History.
- `VideoStateStore` posts `.videoStateDidChange` after each save or clear, and the row loads the positions again.
- "Remove from Continue Watching" and "Not Interested" clear the position. The video stays in History.
- The row is hidden when Watch History is not enabled.

### BrowseViewModel (`Sources/NonstopIOS/ViewModels/BrowseViewModel.swift`)
Full-page feed driver (mirrors Android BrowseFragment).

**Load Flow for .home**:
```swift
case .home:
    let rows = try await api.fetchHomeRows()
    videoGroups = rows  // List of shelves with layout: .row
```

**For other sections** (subscriptions, history, etc.):
```swift
case .subscriptions:
    let group = try await api.fetchSubscriptions()
    videoGroups = group.videos.isEmpty ? [] : [group]
```

## Video Rendering (UI Layer)

### HomeView (`Sources/NonstopIOS/Views/Home/HomeView.swift`)
- Shows chip bar at top (Home, Subscriptions, History, Playlists, Channels, optional: Shorts, Music, Gaming, News, Live, Sports)
- When `.home` section selected: displays `homeShelves` (multi-section layout)
- When other section selected: displays `sectionFeed` (full grid)

**Home Shelves Rendering**:
```swift
private var homeShelves: some View {
    ScrollView {
        VStack(alignment: .leading, spacing: 28) {
            ForEach(homeVM.sections) { state in
                if state.isLoading || !state.videos.isEmpty {
                    shelfView(state: state)
                }
            }
        }
    }
}

// Each shelf is a horizontal scroll:
let videos = store.settings.hideShorts ? state.videos.filter { !$0.isShort } : state.videos
ScrollView(.horizontal) {
    LazyHStack(alignment: .top, spacing: 16) {
        ForEach(videos) { video in
            VideoCardView(video: video)
                .frame(width: tvOSCardWidth)
        }
    }
}
```

### BrowseView (`Sources/NonstopIOS/Views/Browse/BrowseView.swift`)
Renders content in two layouts:

**Compact layout** (list):
- Row shelves displayed as horizontal ScrollView
- Grid videos displayed as vertical list with Dividers

**Grid layout** (default):
- Row shelves as horizontal ScrollView
- Grid videos arranged in 2-column grid on phone/tablet

**Shorts Filtering**:
```swift
let hideShorts = settings.settings.hideShorts
let rowGroups = vm.videoGroups.filter { $0.layout == .row }.map { g in
    guard hideShorts else { return g }
    var copy = g
    copy.videos = g.videos.filter { !$0.isShort }
    return copy
}
let gridVideos = vm.videoGroups
    .filter { $0.layout != .row }
    .flatMap(\.videos)
    .filter { !hideShorts || !$0.isShort }
```

### VideoCardView (`Sources/NonstopIOS/Views/Browse/VideoCardView.swift`)
- Does **NOT** visually differentiate shorts from regular videos in rendering
- Both are rendered with same layout (compact or grid)
- Shorts are distinguished only by `video.isShort` flag during filtering

## Content Type Mixing

### Current Behavior
1. **Home feed** (`fetchHomeRows`) returns mixed content: some shelves contain only regular videos, some might have shorts
   - Shorts appear as individual items mixed within regular video rows
   
2. **Shorts section** (`fetchShorts` → browse ID `"FEshorts"`) returns dedicated shorts feed
   - Browse ID: `"FEshorts"` parsed via `parseReelItemRenderer` or `parseVideoGroup`
   - Videos have `isShort: true`

3. **Settings** (`AppSettings.hideShorts`):
   - Users can toggle `hideShorts` to filter out shorts from all feeds
   - Applied during view rendering, not at API layer

4. **Home view rendering**:
   - Shelves are rendered as horizontal scrolls
   - Shorts within shelves are not visually differentiated; not auto-separated into own shelf

### No Explicit Separation
- The API doesn't separate shorts from regular videos in the home shelves
- Both types can appear mixed in the same VideoGroup
- Separation is only done if `hideShorts` is enabled in settings
- No automatic "Shorts shelf" created from mixed content

## Continuation & Pagination
A TVHTML5 feed response has two types of token (`parseVideoGroup`):

- **Feed token** (`sectionListRenderer.continuations`, `sectionListContinuation.continuations`): gives the next page of the feed. It is `VideoGroup.nextPageToken`.
- **Shelf token** (`horizontalListRenderer.continuations`): gives more items of one shelf only (`horizontalListContinuation`), and no feed token. It is in `VideoGroup.shelfTokens`.

`FeedPager` chooses the token for each "load more": the feed token while the feed has one, then the shelf tokens one at a time. The Home chip and the Recommended chip use it.

- One scroll to the end sends one request. If the page adds no card to the grid, `HomeViewModel` asks for the next page, at most `maxPagesPerScroll` times.
- A failed request keeps its token. The footer shows "Could not load more videos" with "Try again".
- The Shorts row pages its search only. It does not use the pages of the video grid.
- New videos are appended and deduplicated by video ID. The feed is never sorted again.

## Architecture Summary
```
API Layer (InnerTubeAPI)
├─ fetchHomeRows() → [VideoGroup]     {rows with layout: .row}
├─ fetchSubscriptions()
├─ fetchShorts()
└─ parsing:
   ├─ parseVideoRenderer()            → isShort: reelWatchEndpoint != nil
   ├─ parseReelItemRenderer()         → isShort: true
   └─ parseTileRenderer()             → isShort: "TILE_STYLE_YTLR_SHORTS"

ViewModel Layer
├─ HomeViewModel                       {one feed: subscriptions → recommended → popular}
│  └─ fetchPage(of:token:api:)
│     ├─ subscriptions: api.fetchSubscriptions()
│     ├─ recommended: api.fetchHome()
│     └─ popular: api.search(query: "popular")
└─ BrowseViewModel                     {loads full page for any section}
   └─ fetchSection()
      ├─ home: api.fetchHomeRows()
      ├─ subscriptions: api.fetchSubscriptions()
      └─ ... other sections

View Layer
├─ HomeView                            {shows chip bar + homeShelves or sectionFeed}
│  ├─ homeShelves                      {horizontal scrolls of shelves}
│  └─ sectionFeed                      {full grid/list}
├─ BrowseView                          {alternative full-page view}
└─ VideoCardView                       {unified card rendering; no shorts-specific UI}

Filtering
└─ hideShorts: Bool                    {applied during rendering, filters $0.isShort}
```

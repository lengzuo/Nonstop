# Nonstop

A native Swift/SwiftUI YouTube client for **iPhone**, **iPad**, **Mac**, and **Apple TV**.  
SponsorBlock skip. DeArrow community titles. Google sign-in. Background playback.

![iOS 17+](https://img.shields.io/badge/iOS-17%2B-black?logo=apple) ![tvOS 17.6+](https://img.shields.io/badge/tvOS-17.6%2B-black?logo=apple) ![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple) ![Swift 6.0](https://img.shields.io/badge/Swift-6.0-orange?logo=swift)

---

## Features

### Playback

Nonstop has two players:

- **YouTube embedded player** — the official YouTube IFrame player. YouTube controls the video quality and can show ads.
- **AVPlayer** — plays the stream directly. Background playback, audio-only mode, and the quality picker (144p to 2160p) use this player.

On iPhone and iPad, the app uses AVPlayer when background playback or audio-only mode is on, and changes to the other player if a video cannot start. On Mac, you choose the player in Settings. Apple TV always uses AVPlayer.

- Picture in Picture and mini player
- Queue, autoplay, loop, and shuffle
- Playback speed, seek intervals, and sleep timer
- Chapters (embedded player) and transcript (iPhone, iPad, and Mac)
- Now Playing controls on the Lock Screen
- Comments, Like and Dislike, and Stats for Nerds

### Audio and captions

- Audio track selection with a preferred language
- Caption track selection, text size, and background; the app remembers the language

### Feeds

- Home, Subscriptions, Shorts, History, Search, Playlists, and Library
- Local subscriptions — follow channels without a Google account
- RSS channel feeds, without duplicate videos
- Filters for Shorts, watched videos, premieres, and blocked channels
- Optional iCloud sync for subscriptions, RSS feeds, watch positions, and the queue (off by default)

### SponsorBlock and DeArrow

- SponsorBlock — skip, show a skip button, or do nothing, for each category
- DeArrow community titles and thumbnails (off by default)

### Integrations

- Google sign-in with a device code
- Safari extension — opens YouTube, Shorts, and YouTube Music links in Nonstop (iPhone and iPad)
- Share extension — sends YouTube links from other apps to Nonstop (iPhone and iPad)
- Home Screen widget with videos from the Home page (iPhone and iPad)

### Privacy

- Firebase Analytics and Crashlytics are included; **Disable Analytics & Crash Reporting** in Settings turns them off

---

## Project Structure

```
NonstopIOS/              Swift Package
  Sources/NonstopIOSCore/  models, YouTube API, SponsorBlock, stores
  Sources/NonstopIOS/      SwiftUI views, view models, services
NonstopApp/              Xcode project
  Sources/, NonstopApp/    iPhone, iPad, and Mac app
  Nonstop TV/              Apple TV app
  ShareExtension/          Share extension
  SafariExtension/         Safari extension
  DownloadWidget/          Home Screen widget
  UITests/                 UI tests
Nonstop.xcworkspace/     Xcode workspace (references both above)
docs/                    architecture, decisions, and how-to guides
justfile                 build, test, and lint commands
```

See [docs/architecture.md](docs/architecture.md) for the architecture and [docs/README.md](docs/README.md) for the full list of documents.

---

## Requirements

| Platform | Minimum |
|---|---|
| iOS / iPadOS | 17.0 |
| macOS | 14.0 (Sonoma), native app |
| tvOS | 17.6 |
| Xcode | 16.0 |
| Swift | 6.0 |

---

## Contributing

Pull requests are welcome. See [.github/PULL_REQUEST_TEMPLATE.md](.github/PULL_REQUEST_TEMPLATE.md) for the checklist.  
Never include `Secrets.xcconfig` or `GoogleService-Info.plist` in a pull request.

---

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for the version history.

---

## License

[GPL-3.0](LICENSE). Nonstop is a modified version of an earlier GPL-3.0 project.

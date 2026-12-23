---
status: accepted
date: 2026-12-13
deciders: maintainer
---
# 0010. Choose the iOS playback engine once, at open time, for background play and audio-only

## Context and problem statement

Users want background playback and an audio-only mode that renders no video. TOS (ADR-0006)
cannot keep audio in the background; AVPlayer can, and can play an audio stream alone.
ADR-0007 forbids a handoff during playback, so the app needs a rule for which engine plays.

## Decision

`PlayerEngine.choose` (NonstopIOSCore) picks `.tos` or `.avPlayer` once, when
`PlayerRouter.open` runs. AVPlayer plays when `backgroundPlaybackEnabled` (default false, see ADR-0011) or
`audioOnlyMode` is on, or when TOS hit a fatal embed error. Otherwise TOS plays. The router
reopens a video in TOS when AVPlayer fails, or has no ready item within
`PlaybackTuning.avPlayerStartBudget` (10 s), before any item of that load became ready. It
marks the video for the session (`AVPlayerFallbackMarks`); the AVPlayer mark wins over the TOS
mark, so a video cannot bounce. Audio-only with no audio-only stream plays the normal item with
the layer empty and a toast.

This is not the handoff ADR-0007 forbids: once an item of a load is ready (`didBecomeReady`),
no failure of that load reaches the router. ADR-0006's "TOS is the default on iOS" is now
conditional: TOS is the default only while both settings are off.

## Consequences

- Good: background audio and audio-only work; `PlayerStateStore` detaches the layer.
- Good: a video that AVPlayer cannot start opens in TOS within 10 s, once per session.
- Bad: most iOS playback is back on AVPlayer and its stream risks (ADR-0006); visionOS now
  runs first in `exhaustiveRetry`, because the iOS client often answers SABR-only.
- Bad: a load slower than 10 s, or one that fails in the background, goes to TOS.

## Alternatives considered

- **Hybrid handoff on background**: rejected by ADR-0007 and not re-proposed.
- **Keep TOS as the only iOS engine**: no background audio and no real audio-only mode.

---
status: superseded by ADR-0012
date: 2026-12-23
deciders: maintainer
---
# 0011. Background playback is off by default

## Context and problem statement

ADR-0010 made AVPlayer play while `backgroundPlaybackEnabled` is on, and the setting was on by
default. As a result, most iOS playback used AVPlayer and continued in the background. The YouTube
API Services Developer Policies forbid background play, and App Review guideline 5.2.2 requires
that the terms of the third-party service permit the use.

## Decision

`backgroundPlaybackEnabled` is false by default. Settings version 3 also turns it off once for
stores from an older version, because version 2 turned it on without a user choice. The engine
rule of ADR-0010 does not change, so the TOS player is the default on iOS again (ADR-0006).

## Consequences

- Good: with default settings, iOS plays in YouTube's own player, and audio stops in the background.
- Bad: a user who turned the setting on by choice must turn it on again after the update.
- Open: the "Background Playback" switch stays in Settings, so a user can still turn it on.

## Alternatives considered

- **Change only the default**: installed apps keep the stored value `true`.
- **Remove the switch**: not requested; it stays possible as a later step.

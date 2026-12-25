---
status: accepted
date: 2026-12-24
deciders: maintainer
---
# 0012. Background playback is on by default

## Context and problem statement

ADR-0011 turned background playback off by default, so audio stopped when the app moved to the
background. The maintainer uses the app daily and wants audio to continue without a change in
Settings.

## Decision

`backgroundPlaybackEnabled` is true by default. Settings version 4 also turns it on once for
stores from an older version, because version 3 turned it off without a user choice. The engine
rule of ADR-0010 does not change, so AVPlayer is the default on iOS. The TOS player plays a video
that AVPlayer cannot start.

## Consequences

- Good: with default settings, audio continues in the background.
- Bad: the YouTube API Services Developer Policies forbid background play, and App Review
  guideline 5.2.2 requires that the terms of the third-party service permit the use. Examine this
  default again before an App Store submission.
- Bad: most iOS playback has the stream risks of AVPlayer (ADR-0006).
- Bad: a user who turned the setting off by choice must turn it off again after the update.

## Alternatives considered

- **Keep the default off and use the switch**: rejected by the maintainer.
- **Change only the default**: installed apps keep the stored value `false`.

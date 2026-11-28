# Changelog

All notable changes to Oxyn are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and releases use
[semantic versioning](https://semver.org/).

## [1.0.0] - 2026-11-28

### Added

- YouTube client built on InnerTube: home, search with filters and suggestions,
  channels, playlists, shorts and a watch screen.
- Native playback with `media_kit`, fullscreen, speed control, captions,
  chapters, autoplay, resume and background audio.
- SponsorBlock skipping, DeArrow titles/thumbnails and Return YouTube Dislike.
- Local library: history, watch later, liked videos, subscriptions and playlists,
  with JSON import/export.
- AniFox-derived theming and UI customisation: themes, dynamic colour, AMOLED,
  roundness, scale, card style, home layout, header and navigation styles.
- Discord Rich Presence on Android and desktop.
- Android, iOS, Windows, macOS and Linux targets, with an Android release
  workflow and unsigned iOS verification build.

### Known limitations

- Playback uses muxed streams, so native quality is currently 360p.
- No Google sign-in, personalised home feed or offline downloads.
- InnerTube is unofficial and can change without notice.

[1.0.0]: https://github.com/Arct-Developments/Oxyn/releases/tag/v1.0.0

# Changelog

All notable changes to Oxyn are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and releases use
[semantic versioning](https://semver.org/).

## [1.0.0] - 2026-11-28

### Added

- YouTube client built on InnerTube: home, search with filters and suggestions,
  channels, playlists, shorts and a watch screen.
- Adaptive 720p/1080p playback from separate video and audio streams, with a
  360p muxed fallback.
- YouTube sign-in through Google's own page in an in-app browser, with the
  captured session stored securely, real subscription import and a personalised
  home feed. No Google Cloud project is required.
- Offline downloads with progress, cancellation, a downloads library and local
  playback.
- Liquid glass surfaces with a flat fallback, configurable in settings.
- Native playback with `media_kit`, fullscreen, speed control, captions,
  chapters, autoplay, resume and background audio.
- SponsorBlock skipping, DeArrow titles/thumbnails and Return YouTube Dislike.
- Local library: history, watch later, liked videos, subscriptions and playlists,
  with JSON import/export.
- AniFox-derived theming and UI customisation: a white-on-dark/black-on-light
  default accent, themes, dynamic colour, AMOLED, roundness, scale, card style,
  home layout, header and navigation styles.
- Discord Rich Presence on Android and desktop.
- Android, iOS, Windows, macOS and Linux targets, with an Android release
  workflow and unsigned iOS verification build.
- A static download website for GitHub Pages that lists release assets and
  shows GitHub download counts.

### Known limitations

- HD playback depends on the signature extractor and falls back to 360p.
- Offline downloads are 360p because HD tracks need muxing.
- YouTube sign-in can be refused inside an embedded browser; pasting a
  youtube.com Cookie header is the fallback.
- InnerTube is unofficial and can change without notice.

[1.0.0]: https://github.com/Arct-Developments/Oxyn/releases/tag/v1.0.0

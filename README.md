# Oxyn

<p align="center">
  <img src="assets/images/app_logo.png" width="160" alt="Oxyn logo" />
</p>

<p align="center">
  A beautiful, privacy-first YouTube client for Android, iOS, Windows, macOS and Linux.
  <br />
  Built with Flutter by
  <a href="https://github.com/Arct-Developments">Arct-Developments</a>.
</p>

<p align="center">
  <a href="https://github.com/Arct-Developments/Oxyn/actions/workflows/test-apk.yml"><img alt="Build" src="https://github.com/Arct-Developments/Oxyn/actions/workflows/test-apk.yml/badge.svg" /></a>
  <a href="https://github.com/Arct-Developments/Oxyn/releases"><img alt="Latest release" src="https://img.shields.io/github/v/release/Arct-Developments/Oxyn?label=release" /></a>
  <a href="LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-orange" /></a>
</p>

## What Oxyn is

Oxyn is an unofficial YouTube client. It talks to YouTube's public InnerTube
endpoints directly, so there is no Oxyn account, no API key and no middleman server.
Your subscriptions, history, playlists and settings stay on your device and can
be exported or imported at any time.

Oxyn is not affiliated with YouTube or Google. It does not host or proxy video.

## Features

### Watch

- Native playback with `media_kit` (MPV), including fullscreen, speed control,
  captions with a quick CC toggle and remembered language, volume/brightness
  gestures and 720p/1080p adaptive streams.
- Chapters, description, related videos and comments with comment counts,
  expandable long comments, replies count and copy-to-clipboard.
- Offline downloads with HD video and audio stored separately, a 360p muxed
  fallback, progress details, failure retry, storage totals and a downloads
  library. No on-device muxer is required.
- SponsorBlock segment skipping (intro, outro, sponsor, self-promo, interaction,
  music and filler), configurable per category.
- DeArrow titles and thumbnails, and Return YouTube Dislike counts.
- Autoplay, resume position, watch history and a sleep timer (15/30/45/60
  minutes or end of video).
- Background audio on Android and iOS.

### Browse

- Home feed built from curated topic rails.
- Search with YouTube filters (type, duration, upload date, sort order), search
  history and live suggestions.
- Channels with their videos and Shorts; dedicated Shorts player.
- YouTube playlists and locally created playlists.
- Sign in with your own YouTube account inside the app to import your real
  subscriptions, liked videos and Watch Later, and use a personalised home
  feed. No Google Cloud setup is needed, and the session is stored in the
  device keychain. Syncs are read-only.
- Choose the download quality: automatic, 360p single-file, 720p HD or 1080p
  HD with adaptive audio.
- Your account avatar sits in the Home header. Tap it to switch between the
  main channel and any brand channels on the same login, or manage the account.

### Library

- Watch later, liked videos, subscriptions, history and local playlists.
- Follow channels locally without a Google account.
- Import and export the local library as JSON.

### Make it yours

- A black accent on light surfaces and a white accent on dark surfaces by
  default, plus Material 3 themes, dynamic colour, AMOLED black and custom
  accents.
- Liquid glass navigation and surfaces, with a flat higher-performance fallback.
- Adjustable corner roundness, UI scale, card style, density and navigation
  style.
- Home layout, header style, poster/card variants, thumbnail quality and
  reduced-motion options.
- Optional Discord Rich Presence on Android and desktop.

## Platform support

| Platform | Status | Notes |
| --- | --- | --- |
| Android | Supported | Native playback, background audio, Discord RPC |
| iOS | Supported | iOS 15+, background audio; requires Xcode and signing to install |
| Windows | Supported | Desktop Discord RPC, window management |
| macOS | Supported | Desktop Discord RPC |
| Linux | Supported | Flatpak packaging, desktop Discord RPC |

## Limitations

These are deliberate, documented limits rather than hidden bugs:

- **YouTube sign-in is optional.** Without it, home is curated from topics and
  subscriptions are local. Sign-in loads Google's own page in an embedded
  browser and captures the YouTube session cookies; Google can still refuse
  embedded browsers, so a pasted Cookie header is available as a fallback.
- **Adaptive playback needs the extractor.** 720p and above use separate
  video-only and audio-only streams. If signature extraction fails, Oxyn falls
  back to the 360p muxed stream.
- **Unofficial API.** InnerTube is not a public, stable API. YouTube can change
  it at any time, and some videos, regions or age-restricted content may not
  play.

## Getting started

Requirements:

- Flutter `3.44.0` (pinned in `.fvmrc`; `fvm flutter` works too)
- Dart `3.9.x` or newer
- Platform toolchains for the targets you build
- For iOS: macOS with Xcode 16 or newer and CocoaPods

```bash
flutter pub get
flutter run
```

Builds:

```bash
flutter build apk --release          # Android APK
flutter build appbundle --release    # Play Store bundle
flutter build ios --release          # iOS (needs signing; add --no-codesign to verify)
flutter build macos --release
flutter build windows --release
flutter build linux --release
```

### iOS

The iOS target requires iOS 15 or newer. Before the first build:

```bash
cd ios && pod install && cd ..
```

Open `ios/Runner.xcworkspace` in Xcode and set your signing team. Background
audio is enabled through `UIBackgroundModes` and an `.playback` audio session.
The unsigned CI artifact is a compile verification only; installing on a device
or distributing through TestFlight/App Store needs Apple signing credentials.

### Configuration

Oxyn needs no API keys for browsing or playback. Optional build values:

| Define | Purpose |
| --- | --- |
| `DISCORD_APPLICATION_ID` | Discord Rich Presence on Android/desktop |

```bash
flutter run --dart-define=DISCORD_APPLICATION_ID=your-application-id
```

### YouTube sign-in

No build-time setup is required. Open **Settings → YouTube account → Sign in
with YouTube**, sign in with Google on YouTube's own page, and Oxyn captures the
resulting youtube.com session. Account requests use the same `Cookie` and
`SAPISIDHASH` headers as youtube.com.

The in-app browser presents a regular browser user agent instead of an
embedded-WebView marker so Google accepts the page. If Google still blocks it,
the key button on the sign-in screen accepts
a Cookie header copied from a signed-in youtube.com tab. The session is kept in
the platform keychain and removed on sign-out; it is sent only to YouTube.
Syncing from YouTube imports subscriptions, liked videos and Watch Later into
Oxyn. Oxyn never writes to your YouTube library.

Copy `.env.example` to `.env` if you prefer, then pass the same values with
`--dart-define`. Never commit a populated `.env`.

## Website

`website/` is a static download page designed for GitHub Pages. It reads the
latest GitHub release through the public API, lists APK/Windows/macOS/Linux
assets, links direct downloads and shows the download counts reported by
GitHub. No build step or API key is required.

Enable **Settings → Pages → Build and deployment → GitHub Actions** once, then
push to `main` or `oxyn`. The `Deploy website` workflow publishes
`website/` automatically. The page defaults to the
`Arct-Developments/Oxyn` repository and falls back to `vedanimefan/Oxyn`; edit
`data-repo` in `website/index.html` for a different fork.

### Releasing v1

The release workflow accepts `v1`, `v1.0` or `v1.0.0`; a plain `v1` tag builds
the app as version `1.0.0`. Android uses the release keystore when the
`ANDROID_KEYSTORE_*` secrets are present, otherwise it falls back to debug
signing so the v1 APK is still installable. The Play Store bundle is only
uploadable when signed with a real release key.

```bash
git tag v1
git push origin v1
```

## Architecture

```
lib/
  common/              shared models, widgets, preferences, theme
  core/                bootstrap, routing, storage, services
  modules/
    youtube/
      data/            InnerTube client and local store
      models/          videos, channels, playlists, comments, streams
      state/           Riverpod providers
      ui/              home, search, watch, channel, library, settings
    preferences/       appearance and advanced settings
    launch/            splash and startup
```

The data layer lives in `lib/modules/youtube/data/innertube_client.dart`. It
uses the WEB client for browsing and the ANDROID client for playback, with the
headers each client expects. Parsing is intentionally defensive: YouTube
returns several renderer shapes for the same data, and missing fields degrade to
empty states instead of crashing.

Local data is stored as JSON in `SharedPreferences` through `YtStore`; no
database migration is required when the schema grows.

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) for setup,
checks and style, and follow the [Code of Conduct](CODE_OF_CONDUCT.md).

Before opening a pull request:

```bash
flutter analyze --no-pub
flutter test --no-pub
dart format --output=none --set-exit-if-changed lib test
```

Security issues should go through the private process in
[SECURITY.md](SECURITY.md), not a public issue.

## Credits

- [AniFox](https://github.com/ItzFallenMe/AniFox) by ItzFallenMe — the UI,
  theming and preference foundation this app is derived from (GPL-3.0).
- [Flow](https://github.com/aedev-group/Flow) — behaviour and InnerTube client
  reference for the YouTube feature set.
- [KatMusic](https://github.com/Arct-Development/KatMusic) — Discord Rich
  Presence and cookie-based YouTube sign-in reference.
- [SponsorBlock](https://sponsor.ajay.app/),
  [DeArrow](https://dearrow.ajay.app/) and
  [Return YouTube Dislike](https://returnyoutubedislike.com/) — public community
  APIs.
- `media_kit` and MPV for playback, and the Flutter and Dart communities.

Third-party license notices are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Legal

Oxyn is an independent, unofficial client. It is not affiliated with, endorsed
by or sponsored by YouTube, Google or any content owner. Oxyn does not host,
upload, download or redistribute video. All media is requested from YouTube's
public endpoints and streamed directly to the device.

Using a third-party client may conflict with YouTube's Terms of Service. You are
responsible for how you use this software and for complying with the laws of
your country. The software is provided without warranty; see the license.

## License

Oxyn is free software licensed under the **GNU General Public License v3.0**.
See [LICENSE](LICENSE).

# Third-party notices

## AniFox

Oxyn's UI, theming system, preference modules and several shared widgets are
derived from [AniFox](https://github.com/ItzFallenMe/AniFox) by ItzFallenMe.
AniFox is licensed under the GNU General Public License v3.0.

## Flow

The YouTube feature set and InnerTube request/response handling were informed by
[Flow](https://github.com/aedev-group/Flow), a Kotlin YouTube and YouTube Music
client licensed under the GNU General Public License v3.0. No Flow source code is
compiled into Oxyn; behaviour and API contracts were reimplemented in Dart.

## KatMusic

The Discord Rich Presence integration was informed by
[KatMusic](https://github.com/Arct-Development/KatMusic).

## Community APIs

Oxyn optionally queries these public, community-run services:

- [SponsorBlock](https://sponsor.ajay.app/) — crowd-sourced sponsor segments.
  SponsorBlock data is licensed under
  [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
- [DeArrow](https://dearrow.ajay.app/) — community titles and thumbnails.
- [Return YouTube Dislike](https://returnyoutubedislike.com/) — dislike counts.

These services are independent of Oxyn and have their own terms and privacy
policies.

## Flutter packages

Oxyn uses open-source Flutter and Dart packages listed in `pubspec.yaml`,
including `media_kit`/MPV for playback, `flutter_riverpod`, `go_router`,
`cached_network_image`, `flutter_launcher_icons` and `image`. Their licenses are
available in the respective package repositories and in the generated
`NOTICES` file of a release build.

## YouTube

YouTube is a trademark of Google LLC. Oxyn is not affiliated with, endorsed by or
sponsored by Google or YouTube. No YouTube code or media is bundled with Oxyn.

Oxyn-specific changes and the overall application are maintained by
[Arct-Developments](https://github.com/Arct-Developments) and licensed under the
GNU General Public License v3.0. See the root [`LICENSE`](LICENSE).

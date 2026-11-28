# Contributing to Oxyn

Thanks for taking the time to improve Oxyn. By participating you agree to follow
the [Code of Conduct](CODE_OF_CONDUCT.md).

## Ways to help

- **Bug reports** — include the app version, platform, steps to reproduce and
  what you expected. Player issues should mention the video ID when possible.
- **Feature requests** — describe the problem you want solved, not only the
  solution. Small, focused proposals are easiest to review.
- **Code** — fix an issue, improve the InnerTube parsers, or polish the UI.
- **Docs** — corrections to the README and setup instructions are welcome.

Please do not open public issues for security problems. See
[SECURITY.md](SECURITY.md).

## Requirements

- Flutter `3.44.0` (pinned in `.fvmrc`)
- Dart `3.9.x` or newer
- Platform toolchains for the targets you build
- macOS with Xcode 16+ and CocoaPods for iOS work

## Local setup

```bash
flutter pub get
flutter run
```

For iOS, install pods once before opening the workspace:

```bash
cd ios && pod install && cd ..
open ios/Runner.xcworkspace
```

No API keys are required. Discord Rich Presence is optional and takes a
`DISCORD_APPLICATION_ID` dart define.

## Before opening a pull request

```bash
flutter analyze --no-pub
flutter test --no-pub
dart format --output=none --set-exit-if-changed lib test
```

Keep pull requests small and scoped. One logical change per pull request is
easier to review than a mixed refactor.

## Code style

- Follow the existing structure and naming. YouTube code lives in
  `lib/modules/youtube/` with `data`, `models`, `state` and `ui` folders.
- Prefer small widgets and providers over large screens with inline logic.
- Parsers must tolerate missing or renamed InnerTube fields. Never let an
  unexpected renderer shape crash a screen; degrade to an empty state.
- Do not add banner comments or commented-out code.
- Match the existing Material 3 theme. New UI should work at 360px wide, on
  tablets and on desktop.
- Run `dart format` on files you touch.

## Commit messages

Write a short imperative subject line, then a sentence or two explaining why the
change was made. Reference issues with `Fixes #123` when applicable.

## Secrets

`.env` files, keystores, provisioning profiles and downloaded media must never
be committed. The repository ignores `.env*` except `.env.example`. If you find
a committed secret, report it privately instead of opening an issue.

## Licensing

Oxyn is licensed under the GNU General Public License v3.0. By contributing, you
agree that your contributions are provided under that license.

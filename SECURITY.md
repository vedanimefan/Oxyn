# Security policy

## Supported versions

Security fixes land on the current `anifox` branch and the latest release. Older
releases are not maintained.

## Reporting a vulnerability

Please do **not** open a public issue for security problems. Use GitHub's private
vulnerability reporting:

1. Open the repository's **Security** tab.
2. Choose **Report a vulnerability**.
3. Include the affected version or commit, platform, reproduction steps and the
   impact you expect.

If private reporting is unavailable, contact the maintainer through the profile
linked in the README and ask for a private channel before sharing details.

You can expect an acknowledgement within a few days. Fixes are prepared
privately and disclosed with a release note once users can update.

## Scope

In scope:

- The Flutter app in `lib/`
- Credential handling, local storage and backup import/export
- URL handling for YouTube links and deep links
- Content injection or script execution through metadata, captions or comments
- Dependency and build configuration issues

Out of scope:

- YouTube, Google or third-party service outages and API changes
- Issues that require a modified device, rooted OS or physical access
- Denial of service through unusually large local files
- Videos that are unavailable, region-locked or age-restricted by YouTube

## Handling secrets

Oxyn ships no API keys and has no account system. Discord's application ID is a
public identifier. If a report includes a secret, redact it; rotate anything
that may have been exposed.

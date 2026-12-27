## Why

The owner installs tortotrack from the APK in the repository and wants the app
to tell her when a newer version is on GitHub (decision E25). The repository
marks versions with git tags `vX.Y.Z`; the APKs are attached to the GitHub
Release of each tag as `tortotrack-vX.Y.Z-arm64.apk` (up to 0.6.1 they were
files in the repo folder `releases/`).

## What Changes

- New `lib/src/update_check.dart`: one GET to
  `https://api.github.com/repos/c4ssiopeia/tortotrack/tags?per_page=100` with
  dart:io `HttpClient` (no new dependency). Only the headers
  `Accept: application/vnd.github+json` and `User-Agent: tortotrack` (Dart's
  own User-Agent and `Accept-Encoding` removed), no redirects, 10 s timeout,
  64 KB response cap. Defensive JSON parsing; only tags matching
  `^v\d+\.\d+\.\d+$` count; semver compare against `appVersion`. Every error
  is a silent "unknown".
- Automatic check on app start (only the app shell wires it): at most once
  per 24 h (timestamp in SharedPreferences, stored before the request; a clock
  set back checks again), only while the setting is on. The setting defaults
  to OFF (owner decision E25, changed): no network request unless the user
  switches it on or taps "Check for updates".
- Today: banner "tortotrack vX.Y.Z is available" with "Download" (opens
  `https://github.com/c4ssiopeia/tortotrack/releases/latest` via the
  https-only `openExternalLink`) and × (hides the banner for that version).
- About: section "Updates" with a switch "Check automatically once a day",
  the note "Your data never leaves your phone. The only internet use is this
  optional check for a new version on GitHub — no personal data is sent.", a "Check for updates" button and a result line (up to
  date / new version with Download / couldn't check). Plus the owner's logo
  credit "Logo: CosmicMara (drawn by the app's owner)" under the authorship.
- Android: the release manifest gets `android.permission.INTERNET` (its only
  permission); `allowBackup="false"` and the data-extraction rules stay.
  Manifest comments, pubspec comments, CHANGELOG, release notes and the
  `security-release` spec no longer claim "no internet permission".

## Impact

- Code: `lib/src/update_check.dart` (new), `lib/pages/today_screen.dart`,
  `lib/pages/about_screen.dart`, `lib/main.dart`, `lib/pages/why_screen.dart`
  (comment), Android manifests, `pubspec.yaml` (comments).
- Tests: `test/update_check_test.dart` (semver, parsing, throttle, setting,
  fetcher against a local loopback server), `test/update_check_widgets_test.dart`,
  `test/manifest_test.dart`; goldens `about_*` regenerated,
  `today_update_banner_*` new. Tests never reach the network (fake fetcher).
- Privacy: the app now contacts api.github.com (at most daily, opt-out). No
  user, device or app data is sent; GitHub sees the IP address and the
  User-Agent `tortotrack`.
- README still says "No internet permission"; the README owner updates it.

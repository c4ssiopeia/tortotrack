## Why

Connect the Today screen to the
Suggested limits page, lock down privacy on Android (Lastenheft "Sicherheit",
decision D5), sweep the code for injection and validation gaps, and prepare the
release (version, README, release notes, changelog).

## What Changes

- Today's "Suggested limits" link opens the real page (wired in `lib/main.dart`
  via `openSuggestedLimits`, "Back to today" link). A small, non-blocking hint
  "Your weight changed by 5 kg or more — get new limits?" appears on Today when
  `shouldOfferNewLimits()` says so; it only opens the page, limits never change
  silently. The placeholder page is removed.
- Android: release manifest without INTERNET (debug/profile keep it for Flutter
  tooling, explained in comments); `allowBackup="false"`,
  `fullBackupContent="false"`, `dataExtractionRules` excluding every domain from
  cloud backup and device transfer (Android 12+).
- Security sweep: `upsertEntry` rejects invalid dates and weights outside
  20–500 kg; the List edit field gets a length cap. SQL, CSV quoting and link
  schemes were checked and already safe.
- Version 0.6.0+12 with a test that About's version equals pubspec.yaml.
- Export sub-page goldens; README for v0.6; English release notes; CHANGELOG
  section `[0.6.0] - 2026-12-26`.

## Impact

- Code: `lib/main.dart`, `lib/pages/{today_screen,limits_screen,why_screen,
  table_screen}.dart`, `lib/database/database.dart`.
- Android: `android/app/src/main/AndroidManifest.xml`,
  `android/app/src/main/res/xml/data_extraction_rules.xml`, debug/profile
  manifest comments.
- Tests: `test/today_screen_test.dart`, `test/tally_db_test.dart`,
  `test/version_test.dart`, goldens `today_hint_*`, `export_*`.
- Docs: `README.md`, `CHANGELOG.md`, `docs/v0.6/RELEASE_NOTES.md`.
- No new dependencies, no database schema change.

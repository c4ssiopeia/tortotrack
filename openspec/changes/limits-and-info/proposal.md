## Why

The data layer (package A) can compute and store suggested limits, but the user has
no way to see or apply them yet. The Lastenheft also asks for an info page with the
method, studies and a health notice, new Settings entries, and (owner override 4) an
honest "About this app" page. Links must only open in the external browser.

## What Changes

- New "Suggested limits" page (`lib/pages/limits_screen.dart`) per
  `docs/v0.6/mockup/Limits*.dc.html`: current trend weight, energy use as "My value"
  or "Estimate", goal Lose/Maintain, "Eat less by" stepper, result card with target,
  tallies, grams and source links. Nothing is applied before "Use these limits".
  Inputs are validated and stored via `EnergyPrefs` (never exported).
- 5 kg rule: a hint on the page plus `shouldOfferNewLimits()` for the Today screen.
- New "Why it works this way" page (`why_screen.dart`) with the mockup texts, sources
  and health notice.
- New "About this app" page (`about_screen.dart`): authorship, version, licence,
  source link, privacy sentence, licences page.
- Settings restyled per `Settings*.dc.html`; sub-pages open inside the Settings tab;
  the delete-all dialog names weights, tallies, categories and energy inputs.
- New dependency `url_launcher`; links open with
  `LaunchMode.externalApplication`, https only. Android `<queries>` entry for
  VIEW/https; no INTERNET permission.

## Impact

- Code: `lib/pages/{limits,why,about,settings}_screen.dart`, `pubspec.yaml`,
  `android/app/src/main/AndroidManifest.xml` (queries only).
- Tests: `test/limits_form_test.dart`, `test/limits_info_widgets_test.dart`,
  `test/goldens/limits_info_test.dart` (+ PNGs).
- No database schema change.

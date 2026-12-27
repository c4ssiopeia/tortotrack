## Why

v0.6.0 adds daily tallies for a few calorie-dense food groups and suggested limits
derived from energy use (see `docs/v0.6/Lastenheft.md`). The UI packages need a
tested data and logic layer first.

## What Changes

- Database version 2 (`onUpgrade` keeps v1 weights): tables `categories` and
  `tally_entries`, seeded with three fixed categories.
- Repository API on `AppDatabase` for categories and tallies, days-within-limit,
  and a "delete all data" that also wipes tallies, categories and energy inputs.
- `lib/src/limits.dart`: pure limit/energy calculation, `needsNewLimits`, plateau helper.
- `lib/src/energy_prefs.dart`: energy inputs in SharedPreferences (never exported).
- `lib/src/tally_csv.dart`: tally CSV export with RFC-4180 quoting and
  formula-injection neutralisation.
- Weight CSV: hardened import; Fourmilab export without identifying metadata.

## Impact

- Code: `lib/database/*`, `lib/src/*`, minimal call-site edits in `settings_screen.dart`.
- No new dependencies. No UI changes.

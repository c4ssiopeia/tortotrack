## Why

Swiping a List row to the left deleted its weight. That gesture took the
horizontal swipe away from the tabs, so moving from List to Graph got stuck on
rows with a weight. The owner wants to delete by tapping instead, far away from
the − / + buttons so it cannot happen by accident.

The Suggested limits page capped the deficit at 600 kcal or 25 % of the energy
use and accepted a daily use of 1200 to 6000 kcal only. The owner does not want
the app to restrict people; it should only refuse negative values.

## What Changes

- List: rows have no swipe action any more; a horizontal swipe switches tabs.
- Day sheet: "Delete…" at the bottom left, below Done, only when the day has
  something to delete. A dialog names the day and offers what applies: weight
  only, weight and tallies (or just the one that exists), Cancel.
- Database: `deleteDay` (weight and tallies in one transaction, one change
  signal) and `deleteTalliesForDate`. Tallies of archived categories are
  deleted for past days and kept for today, like the existing edit rule.
- A half-typed weight is saved before the dialog opens; once a deletion is
  chosen nothing in the sheet can save any more.
- Suggested limits: daily use is any number above 0; "Eat less by" goes from 0
  to the energy use, so the target is never negative. If the use adjusted to the
  trend is 0 or less, a message replaces the result.
- A neutral, non-blocking note for a target below the basal metabolic rate
  (Estimate) or below 1200 kcal (My value).
- The saved deficit is stored as chosen, not reduced to a half-typed daily use.
- Unchanged: age 18 to 100 for Estimate, all weight ranges, at least 1 tally.

## Impact

- Code: `lib/widgets/day_sheet.dart`, `lib/pages/table_screen.dart`,
  `lib/database/database.dart`, `lib/src/limits.dart`,
  `lib/pages/limits_screen.dart`.
- Tests: `test/day_sheet_test.dart`, `test/tally_db_test.dart`,
  `test/goldens/list_graph_test.dart`, `test/limits_test.dart`,
  `test/limits_form_test.dart`, `test/limits_info_widgets_test.dart`, goldens
  `day_sheet_*` and `limits_*`.
- No new dependency, no schema change.

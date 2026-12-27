## Why

After the first real use of v0.6.0 the owner forgot to tally yesterday and
could not fix it: tallies could only be set for today (decision E22). In the
same release she asked that a day start at 03:00 so late-night snacks count
towards the evening (E23, the rule must be visible), and for concrete
150 kcal examples for "Sweets and snacks" (E24).

## What Changes

- List: tapping today or a past day opens a day sheet (bottom sheet, category
  sheet style) titled with the date ("Thu, Dec 24"; "Today · …" for today).
  It holds the weight card of that day (20–500 kg, ±0.05, 2 decimals, kg/lbs,
  decimal separator, errors inline) and one tally row per active category;
  archived categories appear only on days with their tallies and stay
  editable. Changes save immediately; the List row updates live. Future days
  are never listed or opened. Swipe-to-delete of weights is unchanged.
- Database: tallies for archived categories are accepted for days before
  today. A new row for a past day snapshots the CURRENT limit (unchanged
  behaviour, now documented).
- Logical day: `lib/src/logical_day.dart` (`dayStartHour = 3`,
  `logicalToday`) is the single source of "today" (Today, List, Graph window,
  database, start month, month picker). Today shows the date of the logical
  day and between 00:00 and 03:00 a hint "Still counts as … — the new day
  starts at 3:00"; it re-checks at midnight, 03:00 and on resume. Why page:
  one section explains the rule.
- Sweets and snacks: info view shows three 150 kcal examples as a hint line
  and the rest in the paragraph (from code, so existing installs get it).
- Version 0.6.1+13.

## Impact

- Code: `lib/widgets/day_sheet.dart` (new), `lib/src/logical_day.dart` (new),
  `lib/pages/table_screen.dart`, `lib/pages/today_screen.dart`,
  `lib/pages/graph_screen.dart`, `lib/pages/why_screen.dart`,
  `lib/widgets/tally_row.dart`, `lib/widgets/weight_today_card.dart`,
  `lib/widgets/category_sheet.dart`, `lib/src/tally_presets.dart`,
  `lib/src/month_header.dart`, `lib/main.dart`, `lib/database/database.dart`.
- Tests: `test/day_sheet_test.dart`, `test/logical_day_test.dart`, goldens
  `day_sheet_*`, `today_after_midnight_*`, `today_edit_sweets_*`; existing
  Today/List/Why goldens regenerated.
- No new dependency, no schema change.

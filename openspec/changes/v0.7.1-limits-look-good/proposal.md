## Why

With a limit, staying below it is as good as using it up, and 0 is fine too. Today
filled used slots green and left free ones grey, so a row read like a bar to be
filled: 3 of 3 looked done, 0 of 1 looked missing. For a goal it is the other way
round: too little is what matters, but it was shown in neutral grey.

## What Changes

- Green replaces grey. Red means too much for a limit and too little for a goal.
- Used slots are filled, slots without a tally are outlined: green for room left,
  red for what is missing for a goal. The bar for many slots follows the same rules
  and keeps at least 8 px for a small part, so 21 of 20 still shows its red end.
- The check means "full": a limit used up exactly, or a goal reached or passed.
- Before anything is logged that day everything is green without a check.
- The check no longer changes dots into a bar: its room is always reserved. At 390 dp
  a row with 7 slots is therefore always a bar.
- The row keeps its height when the check appears or a digit is wider, also with large
  text. Large text may use a third line.
- Day sheet: the room of "Delete…" is always reserved, so the buttons do not move when
  the first entry is added or the last one removed.
- Graph card: a missed goal is drawn in red like an exceeded limit.
- "+" stops at 42 tallies a day (before: 99) and is then disabled. A higher stored
  count is kept until "−" lowers it.
- Screen readers hear "within limit", "over limit", "goal reached" or "below goal".
- Unchanged: the row text, just count, the List text, the database version.

## Impact

- Code: `lib/widgets/{tally_row,day_sheet,today_palette}.dart`,
  `lib/pages/{today,graph}_screen.dart`, `lib/database/{tally_models,database}.dart`,
  `lib/src/{tally_presets,theme}.dart` (comments only in the theme).
- Tests: extended unit and widget tests, goldens with tally rows, README screenshots
  (now in dark mode).
- No new dependency.

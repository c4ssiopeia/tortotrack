## Why

A category could only be a limit or a plain count. People who want to gain weight
need the opposite: a number to reach. The Suggested limits page offered Lose or
Maintain although Settings already has that choice, and treated Gain as
Maintain. The caps of 5 categories and 8 a day restricted people without need.

## What Changes

- Each category is a limit (at most), a goal (at least) or just a count. "Just
  count" is always available.
- Today uses the same words for limits and goals. A reached goal is green with a
  check and stays so above the goal; below it is neutral. Screen readers hear
  "goal reached" or "over limit".
- Lose / Maintain / Gain is set only in Settings. Suggested limits reads it live:
  "Eat less by", "Eat more by" (default 300 kcal, stored separately) or neither.
- "Use these limits" with Gain makes Oil and Nuts goals and Sweets a limit; with
  Lose or Maintain all three are limits. As before, a fixed category set to "Just
  count" gets a number again.
- Daily numbers go up to 20 (goals from 1, limits from 0). Suggestions are capped
  at 20 on the page, so it shows what will be saved.
- More than 10 slots, or too little room, turn the dots of a row into one bar.
- Any number of categories can be active; from 5 on Today recommends up to 5.
- Graph card: "Days on target, last 7 days". A goal day counts when reached.
- Tally CSV: new last column `kind` (limit, goal or count).
- The number fields on Suggested limits save when typing is done: submitted, focus
  lost, field or page left, or "Use these limits". A tap on a stepper or pill saves
  only what it changes. The steppers change the requested deficit, in steps of 50;
  the energy use limits only the calculation and the number shown. So a half-typed
  number can never shrink the stored deficit. If the request is above the energy
  use, the first taps on − may not change the number shown.
- Database version 3: `categories.kind`, `tally_entries.kind_at_day`, and a
  `daily_limit` CHECK of 0 to 20. SQLite cannot change a CHECK, so both tables are
  rebuilt inside the upgrade transaction.

## Impact

- Code: `lib/database/*`, `lib/src/{limits,energy_prefs,tally_presets,tally_labels,tally_csv}.dart`,
  `lib/widgets/{tally_row,category_sheet,day_sheet}.dart`,
  `lib/pages/{today,limits,graph,settings,why}_screen.dart`, `lib/main.dart`.
- Tests: new `test/migration_v3_test.dart`, extended unit and widget tests, new
  goldens `today_goal_*`, `today_many_*`, `today_edit_goal_*`, `limits_gain_*`.
- No new dependency.
- Going back to an older app: from this version on, the app refuses a database of a
  newer version with a message and leaves the file unchanged. The released v0.6.1
  has no such guard: it opens a version 3 file and marks it as version 2, and the
  next upgrade then turns all goals into limits.

## Intended: days without a tally

Owner decision (2026-12-27). A logged day without a tally has no snapshot, so it is judged by what the category
is now: after a limit becomes a goal, earlier days with 0 tallies count as "goal not
reached". Days with a tally keep their own rule.

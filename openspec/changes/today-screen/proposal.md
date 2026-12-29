## Why

Today becomes the start tab of v0.6.0 (Lastenheft "Today", "Kategorien"; mockups
`docs/v0.6/mockup/Today*.dc.html`, `TodayAdd*.dc.html`). Daily use must take under a
minute: see the trend, enter the weight, tap a few tallies.

## What Changes

- Replace the placeholder `TodayScreen` with the real screen: turtle shell panel with
  the trend (existing EMA), the signed change versus 7 days ago and a mini
  line of the last 8 days; a "Weight today" card (keyboard + −/+ 0.1, kg/lbs,
  decimal separator, empty without an entry; replaced in 0.7.2, see the spec); a "Tally" card with one row per active
  category (dots, "1 of 3 × 1 tbsp", −/+ never below 0, over-limit colour, no pop-up);
  a "Suggested limits" link and an "Add category" button.
- Category bottom sheet: suggestions (Sugary drinks, Alcohol) with size chips, name
  (required, ≤ 24), unit (≤ 12), "At most" 0–8 or "Just count", optional info for
  custom categories, info "what 1 tally is" with examples and kcal; edit mode with
  rename, limit change and archive (tallies stay). At most 5 active categories:
  "Add category" is disabled with an explanation.
- Turtle drawing isolated in `lib/widgets/turtle_shell.dart` with a documented swap
  point for the owner's own drawing (owner override 2).
- Hook `TodayScreen.onOpenSuggestedLimits` for package D's Suggested limits page
  (placeholder page until wired).

## Impact

- Code: `lib/pages/today_screen.dart`, new `lib/widgets/{turtle_shell, weight_today_card,
  tally_row, category_sheet, step_button, today_palette}.dart`.
- Tests: `test/today_screen_test.dart`, `test/goldens/today_test.dart` (+ PNGs);
  the shell golden (`test/goldens/shell_*.png`) changes because the start tab now
  shows the real screen.
- No database or dependency changes; uses the package A repository API.

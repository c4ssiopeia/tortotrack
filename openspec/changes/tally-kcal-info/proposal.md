## Why

A tally only helps if people know what it stands for. The app explains this when a
category name is tapped, but the requirements were never written down. This change
documents the behaviour that is already built; it changes no code.

## What Changes

- Tapping the name of an active category on Today or in the day sheet opens "Edit
  category". Below the controls it says what one tally is, with approximate kcal and
  everyday examples.
- Built-in texts exist for the three fixed categories and for the suggestions Sugary
  drinks and Alcohol. They come from the code, not from the database. Cappuccino is no
  longer suggested (since 0.7.2); categories made from it earlier keep their text.
- Sweets and snacks: examples of 150 kcal and the rule "Pack says kcal? Divide by 150."
- Own categories: optional field "What 1 tally is (optional)", at most 200 characters.
- The add sheet is shorter: for Sugary drinks and Alcohol it shows only the WHO line,
  the kcal follow in "Edit category".
- Corrected: the requirement "Sweets examples" (change `past-day-tallies`) still
  described three examples plus the remaining ones. The app shows four, one per line.

## Known limits

- The text belongs to the category, not to the chosen size: Sugary drinks always
  names 350 ml, and Alcohol always lists beer, wine and liquor. It does not follow a
  changed unit.
- The kcal are rough values for orientation. The app does not add them up.

## Impact

- Code (existing): `lib/src/tally_presets.dart`, `lib/widgets/category_sheet.dart`,
  `lib/widgets/{tally_row,day_sheet}.dart`, `lib/database/database.dart`.
- Tests (existing): `test/today_screen_test.dart`, `test/day_sheet_test.dart`.
- No code change, no new dependency, no database change.

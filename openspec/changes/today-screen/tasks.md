## 1. Widgets

- [x] 1.1 `turtle_shell.dart`: placeholder turtle (mockup paths), trend text, 8-day line, swap-point doc
- [x] 1.2 `weight_today_card.dart`: field + −/+ 0.05 (E19), two decimals, kg/lbs, decimal separator, range check
- [x] 1.3 `tally_row.dart`: dots, label, −/+ with semantics and 48 px targets
- [x] 1.4 `category_sheet.dart`: add/edit/archive, suggestions, sizes, limit stepper, info

## 2. Screen

- [x] 2.1 `TodayScreen` with injectable database + clock, live streams, day rollover on resume
- [x] 2.2 "Suggested limits" hook (`onOpenSuggestedLimits`, placeholder page)
- [x] 2.3 "Add category" disabled with explanation at 5 active categories

## 3. Verification

- [x] 3.1 Widget tests: tallies ±, over limit, weight ±0.05 (E19), empty field, validation, max 5
- [x] 3.2 Goldens today light/dark + category sheet light/dark (390×844, real fonts)

## 4. Weight entry (0.7.2)

- [x] 4.1 `weight_input.dart`: automatic decimal point, range, hints
- [x] 4.2 `weight_today_panel.dart` and `weight_entry_sheet.dart` replace the weight field on Today
- [x] 4.3 Tests: `weight_input_test.dart`, `weight_today_panel_test.dart`

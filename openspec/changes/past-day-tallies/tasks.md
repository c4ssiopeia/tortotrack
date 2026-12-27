## 1. Day sheet (E22)
- [x] 1.1 `DaySheet` + `showDaySheet` with weight card and tally rows
- [x] 1.2 List row tap opens the sheet; future days guarded (`canEditDay`)
- [x] 1.3 Archived categories with tallies that day: shown, editable
- [x] 1.4 Database: archived tallies allowed for past days only

## 2. Logical day (E23)
- [x] 2.1 `logicalToday` / `dayStartHour = 3`, routed through every "today"
- [x] 2.2 Today: date line, after-midnight hint, timer at midnight/03:00
- [x] 2.3 List "Today · …", Why page section

## 3. Sweets examples (E24)
- [x] 3.1 `sweetsExamples` in tally_presets; hint line + paragraph in info view

## 4. Tests and release
- [x] 4.1 Widget tests: past-day +, − floor, future guard, weight validation, live row text, 01:30 Today
- [x] 4.2 Unit tests: 02:59 / 03:00 / 23:59 / Jan 1 / DST
- [x] 4.3 Goldens day_sheet, today_after_midnight, today_edit_sweets (light + dark)
- [x] 4.4 Version 0.6.1+13, CHANGELOG, release notes, README

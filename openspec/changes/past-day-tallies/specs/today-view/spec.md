## ADDED Requirements

### Requirement: Day starts at 03:00
The app SHALL treat 00:00–02:59 local time as part of the previous day for every notion of "today" (Today's weight and tallies, the List's today and future guard, days within limit, start month). Today SHALL show the date of this logical day and, between 00:00 and 03:00, the hint "Still counts as <date> — the new day starts at 3:00".

#### Scenario: After midnight
- **WHEN** it is 01:30 on Dec 27 and the user taps "+" on Today
- **THEN** the tally is stored for Dec 26 and the hint names Sat, Dec 26

#### Scenario: Boundary
- **WHEN** the clock reads 03:00
- **THEN** the new calendar day is today

### Requirement: Sweets examples
The info view of the built-in "Sweets and snacks" category SHALL show what one tally (150 kcal) looks like: three examples as a hint line and the remaining ones below.

#### Scenario: Open info
- **WHEN** the user taps "Sweets and snacks" on Today or in the day sheet
- **THEN** the hint line shows "≈ 1 handful of chips (28 g)" among the examples

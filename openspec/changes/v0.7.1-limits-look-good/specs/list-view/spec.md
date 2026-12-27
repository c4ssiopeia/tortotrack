## ADDED Requirements

### Requirement: Tally rows in the day sheet
The tally rows of the day sheet SHALL look and behave like those on Today. Whether the day is logged SHALL be decided by the weight and tallies of the opened day.

#### Scenario: Forgotten day
- **WHEN** a past day without entries is opened and Oil gets a tally
- **THEN** goals of that day that are not reached turn red

### Requirement: Steady day sheet
The first entry of the day and the removal of its last one SHALL NOT move the sheet or its buttons. The room of the "Delete…" row SHALL always be reserved. While the day has nothing to delete, the row SHALL be invisible, not tappable, not focusable and absent for screen readers.

#### Scenario: Two quick taps on an empty day
- **WHEN** a past day without entries is opened and the user taps twice on the same spot, the "+" of the first category
- **THEN** the first category has 2 tallies and no other category has one

#### Scenario: Last entry removed
- **WHEN** "−" removes the last entry of the day
- **THEN** "Delete…" disappears and "−" and "+" stay where they are

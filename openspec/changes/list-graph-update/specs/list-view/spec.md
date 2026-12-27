## ADDED Requirements

### Requirement: Tallies per day as text
The List SHALL show for each day the tallies of all categories with a count above 0 as short text in category order, separated by " · " (e.g. "Oil 2 · Nuts 1"). A category above its limit of that day SHALL be marked with ", over" and the over-limit colour. A day without tallies SHALL show "No tallies".

#### Scenario: Day with two categories
- **WHEN** a day has 2 oil tallies and 1 nut tally, both within limit
- **THEN** the row shows "Oil 2 · Nuts 1"

#### Scenario: Over limit
- **WHEN** a day has 2 sweets tallies and the limit that day was 1
- **THEN** the row shows "Sweets 2, over" in the over-limit colour

### Requirement: No adding from the List
The List SHALL NOT show a "+" button on empty days or a floating add button; new weights are entered on the Today tab. Existing weights SHALL remain editable by tap and deletable by swipe with confirmation.

#### Scenario: Empty day
- **WHEN** a past day has no weight
- **THEN** its row shows no "+" icon and cannot be swiped away

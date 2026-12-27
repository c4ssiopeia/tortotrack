## MODIFIED Requirements

### Requirement: Tally rows
Each active category SHALL have a row with its name, dots, the text "count of number × unit" (the same for limits and goals; just count: "count × unit · no limit") and − / + buttons. Above a limit the text and dots SHALL use the over-limit colour. From the goal on the text SHALL be green with a check; below it SHALL be neutral. More than 10 slots, or too little room, SHALL be drawn as one bar. The text SHALL not be cut off for normal text size at 320 dp.

#### Scenario: Goal reached
- **WHEN** Nuts (goal 1) gets its first tally
- **THEN** the row shows "1 of 1 × 25 g" in green with a check and a screen reader says "goal reached"

#### Scenario: Over limit
- **WHEN** Nuts (limit 1) gets a second tally
- **THEN** the row shows "2 of 1 × 25 g" in the over-limit colour and no dialog opens

### Requirement: Category sheet
The sheet SHALL offer "Limit (at most)", "Goal (at least)" and "Just count". The stepper SHALL show for the first two only, with "At most N a day" or "At least N a day". From five active categories on Today SHALL recommend up to 5 without blocking anything.

#### Scenario: Five active categories
- **WHEN** five categories are active
- **THEN** the recommendation is shown and "Add category" still works

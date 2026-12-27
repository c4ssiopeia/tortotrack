## ADDED Requirements

### Requirement: Trend panel
The Today screen SHALL show the current trend (existing EMA) inside the turtle shell, the signed change versus the trend 7 days earlier (always in the mockup colour #F0D497, decision E15), and a line of the trend of the last 8 days.

#### Scenario: Falling trend
- **WHEN** the trend is lower than 7 days ago
- **THEN** the change is shown with a minus sign in #F0D497, whatever the goal

#### Scenario: No weights yet
- **WHEN** no weight has been entered
- **THEN** the panel shows no number and asks for today's weight

### Requirement: Weight today
The weight field SHALL be empty when today has no entry, SHALL accept keyboard input with `.` or `,`, SHALL change the value by 0.05 in the user's unit with − and + (owner decision E19, overrides the original 0.1), SHALL always show two decimals, SHALL save via the existing weight upsert, and SHALL respect lbs and the decimal separator setting.

#### Scenario: Step up
- **WHEN** today's weight is 81.40 kg and the user taps +
- **THEN** 81.45 kg is saved for today and shown in the field as "81.45"

#### Scenario: Empty day
- **WHEN** there is no entry for today
- **THEN** the field is empty

### Requirement: Tally rows
Each active category SHALL have a row with its name, dots, the text "count of limit × unit" (also for limit 0, e.g. "0 of 0 × 500 ml beer"; just-count categories "count × unit · no limit"), and − / + buttons; the count SHALL never go below 0; above the limit the dots and the text SHALL use the over-limit colour and show the number, without any pop-up.

#### Scenario: Over limit
- **WHEN** Nuts (limit 1) gets a second tally
- **THEN** the row shows "2 of 1 × 25 g" in the over-limit colour and no dialog opens

#### Scenario: Remove at zero
- **WHEN** the count is 0
- **THEN** − is disabled and the count stays 0

### Requirement: Category sheet
The add sheet SHALL offer the suggestions Sugary drinks and Alcohol with their size choices, SHALL require a name (max 24) and allow a unit (max 12), "At most" 0–8 or "Just count", and SHALL allow at most 5 active categories. Tapping a category name SHALL open an edit sheet to rename, change the limit or archive it (old tallies stay), with an info text on what one tally is.

#### Scenario: Missing name
- **WHEN** the user saves without a name
- **THEN** "Please enter a name." is shown and nothing is saved

#### Scenario: Five active categories
- **WHEN** five categories are active
- **THEN** "Add category" is disabled and the reason is shown

### Requirement: Accessibility
Every − and + button SHALL have a descriptive semantics label and a tap target of at least 48 × 48 px.

#### Scenario: Screen reader
- **WHEN** a screen reader focuses the + of Oil and spreads
- **THEN** it reads "Oil and spreads: add tally"

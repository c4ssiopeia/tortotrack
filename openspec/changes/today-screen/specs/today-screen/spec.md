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
(Changed in 0.7.2.) Without a weight for today the screen SHALL show a large area "Enter today's weight". With a weight it SHALL show − , the value with its unit under the label "Weight today", and +, in the same height, so that nothing below moves. − and + SHALL change the shown value by 0.05 in the user's unit and save at once. The area and the value SHALL open the sheet "Today's weight". Values SHALL always show two decimals and respect lbs and the decimal separator setting. The day sheet of the List keeps its own weight field.

#### Scenario: Step up
- **WHEN** today's weight is 81.40 kg and the user taps +
- **THEN** 81.45 kg is saved for today and shown as "81.45 kg"

#### Scenario: Empty day
- **WHEN** there is no entry for today
- **THEN** "Enter today's weight" is shown, without − and +

### Requirement: Weight sheet
The sheet SHALL use the numeric keyboard of the system, opened at once, with the button directly above it. The button SHALL name the value ("Save 80.45 kg") and SHALL be disabled while the value is missing or outside 20–500 kg. Done and Enter SHALL act like Save. For a stored weight an empty field SHALL turn the button into "Remove weight"; only this button removes, and the tallies of the day SHALL stay. Closing the sheet in any other way SHALL change nothing. Saving and removing SHALL offer "Undo", which restores the exact earlier value. Everything SHALL apply to the day on which the sheet was opened.

#### Scenario: Done on an empty field
- **WHEN** the field of a stored weight is emptied and Done is pressed
- **THEN** the sheet stays open and the weight is kept

#### Scenario: Far from the trend
- **WHEN** the value is more than 2 kg from the trend, or from 250 kg / 550 lbs on without a trend
- **THEN** a hint asks "Correct?" and saving stays possible

### Requirement: Automatic decimal point
When exactly one digit is added at the end and the number without a separator would exceed twice the trend (without a trend, or if lower: the maximum), the separator SHALL be inserted before that digit. This SHALL NOT happen when pasting, deleting or editing in the middle. A typed `.` or `,` SHALL always win over the automatic separator, even if the result is out of range. At most two decimals can be typed.

#### Scenario: Digits only
- **WHEN** the trend is 80 kg and the user types 8045
- **THEN** the field shows "80.45"

#### Scenario: Own point
- **WHEN** the user types 800.45
- **THEN** the field shows "800.45", saving is disabled and the valid range is shown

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

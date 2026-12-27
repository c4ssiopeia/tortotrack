## ADDED Requirements

### Requirement: Day sheet for today and past days
Tapping today or a past day in the List SHALL open a day sheet titled with the date ("Today · …" for today). Future days SHALL NOT be listed or opened. Weights SHALL remain deletable by swipe with confirmation.

#### Scenario: Open yesterday
- **WHEN** the user taps yesterday's row
- **THEN** a sheet titled with yesterday's date opens

### Requirement: Tallies of the opened day
The day sheet SHALL show one tally row per active category plus archived categories that have a tally on that day. "+" and "−" SHALL change the tally of THAT day immediately, "−" never below 0, and the List row SHALL update live. A new tally row for a past day SHALL store the current limit as that day's limit.

#### Scenario: Forgotten tally
- **WHEN** the user opens yesterday and taps "+" on Oil
- **THEN** yesterday has one more Oil tally, today is unchanged, and yesterday's row shows it

#### Scenario: Floor
- **WHEN** a category has 0 tallies on the opened day
- **THEN** "−" is disabled and the count stays 0

### Requirement: Weight of the opened day
The day sheet SHALL show the day's weight, editable by typing or ±0.05 steps, in the user's unit and decimal separator, accepting only 20–500 kg.

#### Scenario: Invalid weight
- **WHEN** the user types 15 kg in the day sheet
- **THEN** nothing is saved and an error is shown in the sheet

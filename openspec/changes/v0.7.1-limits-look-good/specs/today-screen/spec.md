## MODIFIED Requirements

### Requirement: Tally rows
Each active category SHALL have a row with its name, dots, the text "count of number × unit" (the same for limits and goals; just count: "count × unit · no limit", neutral) and − / + buttons. No other words SHALL be shown. Tallies SHALL be filled slots, slots without a tally SHALL be outlined. More than 10 slots, or too little room, SHALL be drawn as one bar with the same colours; the check appearing SHALL NOT change dots into a bar or the wrapping of the text. A row SHALL keep its height while the count changes from 0 to 99. The text SHALL not be cut off for normal text size at 320 dp; with a larger system font it SHALL use up to three lines.

Limit: up to the limit the slots and the text SHALL be green. Tallies above the limit and the text SHALL then use the over-limit colour. The check SHALL show only when the count equals the limit.

Goal: on a logged day (a weight or at least one tally) below the goal, the missing slots and the text SHALL use the over-limit colour. From the goal on slots and text SHALL be green with a check.

On a day without any entry limits and goals SHALL be green without a check.

#### Scenario: Limit not used up
- **WHEN** the day is logged and Oil (limit 3) has 0 or 2 tallies
- **THEN** the row is green without a check and a screen reader says "within limit"

#### Scenario: Limit exactly used up
- **WHEN** Oil (limit 3) has 3 tallies, or Alcohol (limit 0) has 0 on a logged day
- **THEN** the row is green with a check

#### Scenario: Over limit
- **WHEN** Nuts (limit 1) gets a second tally
- **THEN** the row shows "2 of 1 × 25 g" in the over-limit colour without a check and no dialog opens

#### Scenario: Below the goal
- **WHEN** the day is logged and Fruit (goal 3) has 2 tallies
- **THEN** two slots are filled green, one is outlined in the over-limit colour, the text has that colour and a screen reader says "below goal"

#### Scenario: Goal reached
- **WHEN** Nuts (goal 1) gets its first tally
- **THEN** the row shows "1 of 1 × 25 g" in green with a check and a screen reader says "goal reached"

#### Scenario: Large text
- **WHEN** Nuts (limit 1) goes from 0 to 3 tallies at 320 dp with text at 200 %
- **THEN** the row keeps its height and the unit is not cut off

#### Scenario: First and last entry of the day
- **WHEN** the first weight or tally of the day is entered, or the last one removed
- **THEN** goals below their number turn red, or green again, at once

## ADDED Requirements

### Requirement: Highest count
From 42 tallies on the + button SHALL be disabled, look disabled and be announced as disabled. No text or dialog SHALL appear.

#### Scenario: 42 tallies
- **WHEN** a category with 41 tallies gets one more
- **THEN** + is disabled, and − makes it active again

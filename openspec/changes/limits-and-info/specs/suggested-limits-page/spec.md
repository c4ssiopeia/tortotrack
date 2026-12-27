## ADDED Requirements

### Requirement: Suggested limits page
The app SHALL provide a "Suggested limits" page reachable from Settings that shows the
current weight from the trend and, as result, the daily target, the tallies and grams
per fixed category and the source links.

#### Scenario: Acceptance example
- **WHEN** My value is 2500 kcal at 80 kg, the trend is 75 kg, goal Lose, deficit 400
- **THEN** the page shows 2025 kcal and 3 / 1 / 1 tallies

### Requirement: Energy use source
The page SHALL let the user choose "My value" (daily use in kcal and weight at
measurement) or "Estimate" (age from 18, formula Women/Men, activity Low/Medium/High).

#### Scenario: Estimate inputs
- **WHEN** the user switches the energy use to "Estimate"
- **THEN** age, formula and activity inputs replace the My value inputs

### Requirement: Goal and deficit
The page SHALL offer the goal Lose or Maintain and, for Lose only, an "Eat less by"
stepper (default 400, step 50, from 0 to the energy use; the caps of v0.6 were removed
in v0.7).

#### Scenario: Upper bound
- **WHEN** the use is 2425 kcal and the user keeps tapping "+"
- **THEN** the deficit stops at 2425 kcal and the target is 0, never negative

### Requirement: Input validation
The page SHALL accept any daily use above 0 kcal, weight at measurement 30–300 kg and
age 18–100 whole years. With invalid or missing input it SHALL show a message instead
of a suggestion and disable "Use these limits". Only valid values SHALL be stored.

#### Scenario: Daily use not above 0
- **WHEN** the user enters 0 kcal
- **THEN** a message asks for a daily use above 0 kcal and "Use these limits" is disabled

### Requirement: Explicit apply
Limits SHALL only change when the user taps "Use these limits". Then the suggestion
SHALL be applied to the three fixed categories, the current trend SHALL be stored as
the basis of the limits, and a changed Lose/Maintain choice SHALL become the goal.
The limits SHALL stay freely editable afterwards.

#### Scenario: Changing inputs
- **WHEN** the user changes inputs without tapping "Use these limits"
- **THEN** no limit is changed

### Requirement: New limits offer
When the trend is 5 kg or more away from the basis of the current limits, the page
SHALL show a hint, and `shouldOfferNewLimits()` SHALL return true for the Today screen.
Limits SHALL never be changed silently.

#### Scenario: Trend moved 5 kg
- **WHEN** the limits were based on 80 kg and the trend is 75 kg
- **THEN** the hint is shown and no limit changes until the user applies

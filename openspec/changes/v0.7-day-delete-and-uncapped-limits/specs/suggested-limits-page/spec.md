## MODIFIED Requirements

### Requirement: Goal and deficit
The page SHALL offer the goal Lose or Maintain and, for Lose only, an "Eat less by" stepper (default 400, step 50, from 0 to the energy use). The chosen deficit SHALL be stored as chosen.

#### Scenario: Above the old cap
- **WHEN** the use is 2425 kcal and the user raises the deficit to 1000
- **THEN** the target is 1425 kcal

### Requirement: Input validation
The page SHALL accept any daily use above 0 kcal, weight at measurement 30–300 kg and age 18–100 whole years. With invalid or missing input, or when the use adjusted to the trend is 0 or less, it SHALL show a message instead of a suggestion and disable "Use these limits". Only valid values SHALL be stored.

#### Scenario: Low daily use
- **WHEN** the user enters 900 kcal
- **THEN** a suggestion is shown and can be used

#### Scenario: Adjusted use not above 0
- **WHEN** the daily use is 600 kcal at 120 kg and the trend is 80 kg
- **THEN** a message says the adjusted use would be 0 kcal or less

## ADDED Requirements

### Requirement: Low target note
When the target is below the person's basal metabolic rate (Estimate) or below 1200 kcal (My value), the page SHALL show one neutral line of text in the muted style, without icon or warning colour. The note SHALL NOT block anything.

#### Scenario: Very low target
- **WHEN** the target is 1125 kcal with My value
- **THEN** the note is shown and "Use these limits" stays enabled

## ADDED Requirements

### Requirement: Energy use
The app SHALL compute "My value" as measured kcal + 15 × (trend − weight at measurement) and "Estimate" as BMR × 1.55 / 1.85 / 2.2 using the sex- and age-banded BMR formulas (18–29, 30–59, 60+); ages below 18 SHALL be rejected.

#### Scenario: Acceptance example
- **WHEN** use is 2500 kcal measured at 80 kg, trend is 75 kg, goal is Lose and deficit is 400
- **THEN** the target is 2025 kcal and the limits are 3 / 1 / 1 tallies

### Requirement: Deficit
The deficit SHALL default to 400 kcal, SHALL be kept between 0 and the energy use (the caps of v0.6 were removed in v0.7), and SHALL only apply when the goal is Lose.

#### Scenario: Clamping
- **WHEN** use is 300 kcal and a deficit of 400 is requested
- **THEN** 300 kcal is used and the target is 0

### Requirement: Limits in tallies
Oil SHALL be 40 g × target / 2400 (10 g per tally), nuts 50 g × target / 2400 (25 g per tally), snacks 10 % of target (150 kcal per tally); tallies SHALL be rounded down with a minimum of 1.

#### Scenario: Low target
- **WHEN** the target is very low
- **THEN** every category still gets at least 1 tally

### Requirement: Recalculation hints
The app SHALL offer new limits when the trend deviates by 5 kg or more from the weight used for the current limits, and SHALL detect a plateau when the trend changed less than 0.2 kg over 3 weeks.

#### Scenario: 5 kg deviation
- **WHEN** limits were based on 80 kg and the trend is 75 kg
- **THEN** new limits are offered (never applied silently)

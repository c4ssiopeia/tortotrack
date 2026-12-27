## MODIFIED Requirements

### Requirement: Deficit
The deficit SHALL default to 400 kcal, SHALL be at least 0 and at most the energy use, so that the target is never negative, and SHALL only apply when the goal is Lose. There SHALL be no other cap.

#### Scenario: Large deficit
- **WHEN** use is 2000 kcal and a deficit of 1500 is requested
- **THEN** the target is 500 kcal

#### Scenario: Deficit above the use
- **WHEN** use is 300 kcal and a deficit of 400 is requested
- **THEN** the target is 0 kcal

## MODIFIED Requirements

### Requirement: Limits in tallies
Oil SHALL be 40 g × target / 2400 (10 g per tally), nuts 50 g × target / 2400 (25 g per tally), snacks 10 % of target (150 kcal per tally); tallies SHALL be rounded down, with a minimum of 1 and a maximum of 20.

#### Scenario: Huge target
- **WHEN** a formula gives more than 20 tallies
- **THEN** the page shows 20 and 20 is saved

## ADDED Requirements

### Requirement: Surplus
With Gain the target SHALL be the energy use plus a surplus (default 300 kcal, at least 0, no cap besides a technical guard). The surplus SHALL be stored separately from the deficit and wiped by "Delete all data".

#### Scenario: Gain
- **WHEN** use is 2425 kcal and the surplus is 300
- **THEN** the target is 2725 kcal

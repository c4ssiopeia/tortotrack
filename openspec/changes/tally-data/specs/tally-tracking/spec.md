## ADDED Requirements

### Requirement: Schema migration keeps weights
The app SHALL upgrade a version 1 database to version 2 via `onUpgrade` without losing weight entries, and SHALL create the tables `categories` and `tally_entries` seeded with the three fixed categories.

#### Scenario: Update from v0.5.4
- **WHEN** a v1 database with weight entries is opened by the new app
- **THEN** all weight entries are unchanged and the fixed categories exist

### Requirement: Category validation
The app SHALL require a name of 1–24 characters, a unit of at most 12 characters, a daily limit of 0–8 or none ("just count"), and SHALL allow at most 5 active categories.

#### Scenario: Sixth active category
- **WHEN** five categories are active and another one is added
- **THEN** the add is rejected with a validation error

### Requirement: Archiving keeps history
Archiving a category SHALL hide it from the active list and SHALL keep its tally entries.

#### Scenario: Archive with tallies
- **WHEN** a category with tallies is archived
- **THEN** its tallies are still returned for their dates

### Requirement: Tally counting
A tally count SHALL never go below 0, and each stored entry SHALL keep the category limit of that day (`limit_at_day`).

#### Scenario: Decrement at zero
- **WHEN** the count is 0 and the user removes a tally
- **THEN** the count stays 0

### Requirement: Days within limit
A day SHALL count as logged if it has a weight entry or at least one tally. A logged day SHALL count as within limit if no tally exceeds its `limit_at_day` (categories without a tally count as 0). Unlogged days SHALL NOT count.

#### Scenario: Weight-only day
- **WHEN** a day has a weight entry and no tallies
- **THEN** it is counted as within limit

#### Scenario: Empty day
- **WHEN** a day in the window has neither a weight entry nor a tally
- **THEN** it is not counted as within limit

#### Scenario: Over limit
- **WHEN** a day has a tally count above its `limit_at_day`
- **THEN** it is not counted as within limit

### Requirement: Delete all data
"Delete all data" SHALL remove weights, tallies, categories and energy inputs and SHALL re-seed the default categories.

#### Scenario: Wipe
- **WHEN** the user deletes all data
- **THEN** only the three default categories remain and energy inputs are gone

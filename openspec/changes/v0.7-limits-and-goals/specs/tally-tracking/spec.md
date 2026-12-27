## MODIFIED Requirements

### Requirement: Category validation
The app SHALL require a name of 1–24 characters and a unit of at most 12 characters. A category SHALL be a limit of 0–20, a goal of 1–20, or "just count" without a number. The number of active categories SHALL NOT be capped.

#### Scenario: Sixth active category
- **WHEN** five categories are active and another one is added
- **THEN** it is added

#### Scenario: Goal of 0
- **WHEN** a goal of 0 is saved
- **THEN** it is rejected with a validation error

### Requirement: Tally counting
A tally count SHALL never go below 0 or above 99. Each stored entry SHALL keep the number and kind of that day (`limit_at_day`, `kind_at_day`). A change of the category SHALL update today's entry only. A new entry SHALL take the current number and kind of the category. Exception: when the last tally of an entry that a past day had when its day sheet opened is removed, the next tally of that category in the still open sheet SHALL restore the number and kind of the removed entry.

#### Scenario: Limit becomes a goal
- **WHEN** a day had 4 tallies with a limit of 3 and the category becomes a goal
- **THEN** that day still counts as over the limit

#### Scenario: Last tally of a past day removed and added again
- **WHEN** a past day has 1 tally logged as "just count", the category now has a limit of 3, and the user taps − and then + in the day sheet
- **THEN** the day has 1 tally logged as "just count"

#### Scenario: No entry when the day sheet opened
- **WHEN** a past day has no tally of a category with a limit of 3 and the user taps +
- **THEN** the entry is stored with the limit of 3

#### Scenario: Today's entry removed and added again
- **WHEN** today's last tally is removed, the limit is changed from 3 to 5, and a tally is added
- **THEN** the entry is stored with the limit of 5

#### Scenario: Limits applied while a category is archived
- **WHEN** Oil is archived with a limit of 3 and 1 tally today, and suggested limits with 5 for Oil are applied
- **THEN** Oil and today's entry keep the limit of 3

### Requirement: Days within limit
A logged day SHALL count as on target if no tally exceeds its limit and every goal is reached. Without a tally a limit is kept and a goal (as the category is now) is not reached. Unlogged days SHALL NOT count.

#### Scenario: Goal not reached
- **WHEN** a day has a weight and 0 tallies of a goal category
- **THEN** it does not count

#### Scenario: Limit becomes a goal, earlier day without a tally
- **WHEN** an earlier logged day has no tally entry and the category is changed from a limit to a goal
- **THEN** that day is judged by the goal and does not count (intended)

## ADDED Requirements

### Requirement: Upgrade to version 3
Version 1 and 2 databases SHALL be upgraded without losing a row and SHALL end with the same schema as a fresh install. Existing categories and entries SHALL be limits. An unknown stored kind SHALL be read as a limit.

#### Scenario: Update from v0.6.1
- **WHEN** a version 2 database with archived, renamed and "just count" categories is opened
- **THEN** every row is unchanged and has the kind "limit"

#### Scenario: Upgrade fails
- **WHEN** a step of the upgrade fails
- **THEN** the database is still version 2 with identical data

### Requirement: Database of a newer app
The app SHALL refuse to open a database with a higher version than it knows, say that a newer app is needed, and leave the file unchanged. It SHALL NOT delete data.

#### Scenario: Older app installed
- **WHEN** the database has version 4 and the app knows version 3
- **THEN** an error is shown and the file is unchanged

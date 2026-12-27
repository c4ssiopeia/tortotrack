## MODIFIED Requirements

### Requirement: Tally counting
A tally count SHALL never go below 0. "+" SHALL stop at 42. A higher stored count (up to v0.7.0 the maximum was 99) SHALL be kept until "−" lowers it by one. Each stored entry SHALL keep the number and kind of that day (`limit_at_day`, `kind_at_day`). A change of the category SHALL update today's entry only. A new entry SHALL take the current number and kind of the category. Exception: when the last tally of an entry that a past day had when its day sheet opened is removed, the next tally of that category in the still open sheet SHALL restore the number and kind of the removed entry.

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

#### Scenario: Stored count above the maximum
- **WHEN** a day has 50 stored tallies and + is requested, or suggested limits are applied
- **THEN** the count stays 50, and − makes it 49

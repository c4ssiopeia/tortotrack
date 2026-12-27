## MODIFIED Requirements

### Requirement: Days within limit, last 7 days
The card SHALL be titled "Days on target, last 7 days" and list each active category with a number, with 7 marks and "x of 7". A limit day counts when the limit was kept, a goal day when the goal was reached. A missed goal SHALL be drawn like an exceeded limit, in the over-limit colour. A logged day with 0 tallies SHALL have the same mark as a day on which the limit was used up exactly.

#### Scenario: Missed goal
- **WHEN** a logged day has 1 tally and a goal of 2
- **THEN** the day does not count and its mark is an outline in the over-limit colour

#### Scenario: No tally and a full limit
- **WHEN** one logged day has 0 tallies and another has 3 with a limit of 3
- **THEN** both days have the same filled mark and count

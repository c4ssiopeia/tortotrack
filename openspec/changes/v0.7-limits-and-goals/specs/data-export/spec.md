## MODIFIED Requirements

### Requirement: Tally CSV
The tally export SHALL use the header `date,category,unit,limit,count,kind`, where `kind` is `limit`, `goal` or `count` as valid on that day. It SHALL quote fields per RFC 4180, prefix cells starting with `=`, `+`, `-`, `@`, tab or CR with an apostrophe, and SHALL NOT contain age or energy data.

#### Scenario: Goal
- **WHEN** a day has 4 tallies and a goal of 5
- **THEN** its row ends with `5,4,goal`

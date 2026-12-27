## ADDED Requirements

### Requirement: Tally CSV
The tally export SHALL use the header `date,category,unit,limit,count`, quote fields per RFC 4180, prefix cells starting with `=`, `+`, `-`, `@`, tab or CR with an apostrophe, and SHALL NOT contain age or energy data.

#### Scenario: Formula in a category name
- **WHEN** a category is named `=SUM(A1)`
- **THEN** the cell is exported as `'=SUM(A1)`

### Requirement: Hardened weight import
The weight import SHALL reject oversized files and too many rows, and SHALL skip rows with invalid dates or weights outside 20–500 kg.

#### Scenario: Garbage row
- **WHEN** a row has the date 2026-02-30 or weight 9999
- **THEN** the row is skipped

### Requirement: Private Fourmilab export
The Fourmilab export SHALL NOT contain the export time or personal data: the Epoch SHALL be the newest entry date at 00:00:00Z, the user line SHALL contain no name or e-mail, and the diet plan SHALL be neutral zeros (its last field stays 1 for import compatibility).

#### Scenario: Export
- **WHEN** weights up to 2026-03-05 are exported
- **THEN** the Epoch line is `2026-03-05T00:00:00Z`

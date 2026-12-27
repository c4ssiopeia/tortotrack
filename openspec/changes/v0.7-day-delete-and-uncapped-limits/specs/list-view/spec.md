## MODIFIED Requirements

### Requirement: Day sheet for today and past days
Tapping today or a past day in the List SHALL open a day sheet titled with the date. Future days SHALL NOT be listed or opened. List rows SHALL NOT have a swipe action; a horizontal swipe on any row SHALL switch tabs.

#### Scenario: Open yesterday
- **WHEN** the user taps yesterday's row
- **THEN** a sheet titled with yesterday's date opens

#### Scenario: Swipe on a row with a weight
- **WHEN** the user swipes left on a row that has a weight
- **THEN** the Graph tab opens and nothing is deleted

## ADDED Requirements

### Requirement: Delete a day
The day sheet SHALL show "Delete…" at the bottom left, below Done, when the day has a weight or a tally that can be deleted. Tapping it SHALL open a dialog that names the day and offers only the choices that apply. Nothing SHALL be deleted before a choice is made. After a deletion the sheet SHALL close and the List and trend SHALL update.

#### Scenario: Weight and tallies exist
- **WHEN** the user taps "Delete…" on a day with a weight and tallies
- **THEN** the dialog offers "Weight only", "Weight and tallies" and "Cancel"

#### Scenario: Only one of them exists
- **WHEN** the day has only a weight, or only tallies
- **THEN** the dialog offers "Delete weight", or "Delete tallies", and "Cancel"

#### Scenario: Dialog dismissed
- **WHEN** the user cancels or taps outside the dialog
- **THEN** nothing is deleted and the sheet stays open

#### Scenario: Weight field in use
- **WHEN** the weight field has focus while the user deletes the weight
- **THEN** the weight is not saved again by the closing sheet

### Requirement: Archived categories when deleting
Deleting the tallies of a past day SHALL include archived categories. On the logical today, tallies of archived categories SHALL be kept, and the dialog SHALL say so. Which of the two applies SHALL be decided by the day on which the sheet was opened, for the dialog and the deletion alike.

#### Scenario: Archived today
- **WHEN** the user deletes weight and tallies of today and an archived category has a tally today
- **THEN** that tally stays, everything else of the day is deleted

#### Scenario: The day ends in between
- **WHEN** the sheet of today is opened at 02:50 and the deletion is confirmed at 03:05
- **THEN** tallies of archived categories stay, as the dialog said

## ADDED Requirements

### Requirement: Settings entries
Settings SHALL show the entries "Suggested limits", "Why it works this way" and
"About this app", the App settings Goal, Appearance, Units and Decimal separator, and
under "Your data" the entries "Export, share, import" and "Delete all data". Sub-pages
SHALL open inside the Settings tab and offer "Back to settings".

#### Scenario: Open the info page
- **WHEN** the user taps "Why it works this way"
- **THEN** the info page opens with the tab bar still visible

### Requirement: Delete all data dialog
The confirmation of "Delete all data" SHALL state that weights, tallies, categories
and energy inputs are deleted and that this cannot be undone.

#### Scenario: Confirm deletion
- **WHEN** the user confirms the dialog
- **THEN** all weights, tallies, categories and energy inputs are deleted

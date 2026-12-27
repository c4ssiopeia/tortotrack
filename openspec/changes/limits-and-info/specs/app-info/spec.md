## ADDED Requirements

### Requirement: Why it works this way
The app SHALL show an info page with the mockup texts on the trend line, few
categories, weighing and tallying, no AI photo counting and the origin of the limits,
with their source links and the health notice for healthy adults.

#### Scenario: Health notice
- **WHEN** the user opens the info page
- **THEN** the notice about pregnancy, breastfeeding, illness and eating disorders is shown

### Requirement: About this app
The app SHALL show an About page stating that the app was written by Claude
(Anthropic's AI model, using Claude Code) and that ideas, requirements and testing come
from the project owner (GitHub: c4ssiopeia), plus the version, the licence PolyForm
Noncommercial 1.0.0, the source link, "No cloud, no tracking — your data stays on this
device." and an entry to the licences page.

#### Scenario: Licences
- **WHEN** the user taps "Licences"
- **THEN** the licence page with the bundled font licences opens

### Requirement: Links only in the browser
Links SHALL only open in the external browser, only for https URLs. The app SHALL not
need the INTERNET permission for this. A failure SHALL show a short message.

#### Scenario: Tap a source link
- **WHEN** the user taps a source link
- **THEN** the URL is handed to the external browser

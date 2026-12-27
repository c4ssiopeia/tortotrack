## ADDED Requirements

### Requirement: Update check request
The app SHALL learn the newest version only from the GitHub tags API of the repository, with a single GET that carries only the headers `Accept: application/vnd.github+json` and `User-Agent: tortotrack`, follows no redirects, times out after 10 seconds and drops responses above 64 KB. Only tag names matching `^v\d+\.\d+\.\d+$` SHALL count, compared as semantic versions with the app version. Any error SHALL result in a silent "unknown".

#### Scenario: Newer tag
- **WHEN** the app is 0.6.1 and the tags are v0.6.1, v0.10.0 and v1.0.0-rc1
- **THEN** v0.10.0 is reported as available

#### Scenario: Broken answer
- **WHEN** the response is not JSON, too large, late or not HTTP 200
- **THEN** the result is "unknown" and nothing is shown on Today

### Requirement: Automatic check
On app start the app SHALL check at most once per 24 hours and only while the setting "Check automatically once a day" is on; the setting SHALL default to off (owner decision E25, changed), and an install that never touched the setting SHALL count as off. When the setting is off, no request SHALL be sent; the app makes no network request unless the user switches the setting on or taps "Check for updates".

#### Scenario: Default
- **WHEN** the user never touched the setting
- **THEN** the switch shows off and the app sends no request on start

#### Scenario: Second start within 24 h
- **WHEN** the app checked 23 hours ago
- **THEN** no request is sent and a version found earlier is still announced

#### Scenario: Setting off
- **WHEN** the user switched the setting off
- **THEN** the app sends no request on start

### Requirement: Update banner on Today
When a newer version is known, Today SHALL show a banner "tortotrack vX.Y.Z is available" with "Download", which opens https://github.com/c4ssiopeia/tortotrack/releases/latest in the browser, and a dismiss control that hides the banner for that version.

#### Scenario: Dismiss
- **WHEN** the user dismisses the banner for v0.6.2
- **THEN** it does not return for v0.6.2, but returns for a later version

### Requirement: Manual check on About
The About page SHALL offer "Check for updates" with a result line (up to date, new version with Download, or couldn't check), the automatic-check switch and the note "Your data never leaves your phone. The only internet use is this optional check for a new version on GitHub — no personal data is sent."

#### Scenario: Offline
- **WHEN** the user taps "Check for updates" without network
- **THEN** the result line says "Couldn't check. Try again later."

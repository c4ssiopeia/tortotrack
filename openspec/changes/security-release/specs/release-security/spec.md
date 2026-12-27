## ADDED Requirements

### Requirement: Today opens Suggested limits
The "Suggested limits" link on Today SHALL open the real Suggested limits page, and closing that page SHALL return to Today.

#### Scenario: Link tapped
- **WHEN** the user taps "Suggested limits" on Today
- **THEN** the Suggested limits page opens with a "Back to today" link

### Requirement: New-limits hint on Today
Today SHALL show a small, non-blocking hint "Your weight changed by 5 kg or more — get new limits?" when the trend is 5 kg or more away from the weight the current limits were based on; tapping it SHALL open the Suggested limits page; the app SHALL NOT change any limit by itself.

#### Scenario: Trend moved 6 kg
- **WHEN** the limits were set at 76 kg and the trend is about 82 kg
- **THEN** the hint is shown and the limits stay unchanged

#### Scenario: No limits applied yet
- **WHEN** "Use these limits" was never pressed
- **THEN** no hint is shown

### Requirement: Minimal network and no backup on Android
The release build SHALL request no permission except INTERNET, which SHALL be used only by the update check (change `update-check`, decision E25: GitHub tags API, no user or app data sent; before that change the release build had no INTERNET permission). Its data SHALL be excluded from Android cloud backup and device-to-device transfer.

#### Scenario: Release manifest
- **WHEN** the main AndroidManifest.xml is read
- **THEN** its only permission is INTERNET, and it has `allowBackup="false"`, `fullBackupContent="false"` and `dataExtractionRules` that exclude all domains for cloud backup and device transfer

### Requirement: Validated weight storage
The database SHALL refuse a weight entry whose date is not a valid YYYY-MM-DD date or whose weight is not a finite value between 20 and 500 kg.

#### Scenario: Implausible weight
- **WHEN** a weight of 500.1 kg or NaN is saved
- **THEN** the database throws and stores nothing

### Requirement: Version consistency
The version shown on the About page SHALL equal the version in pubspec.yaml (without the build number), checked by a test.

#### Scenario: Release 0.6.0
- **WHEN** pubspec.yaml says `version: 0.6.0+12`
- **THEN** About shows 0.6.0

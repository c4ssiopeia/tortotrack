## MODIFIED Requirements

### Requirement: Update check request
The app SHALL ask the GitHub tags API of the repository for the newest version with one GET. Only tag names matching `^v\d+\.\d+\.\d+$` SHALL count, compared as semantic versions with the app version. If this request fails for any reason or names no such tag, the app SHALL send one GET to `https://github.com/c4ssiopeia/tortotrack/releases/latest` and read the version from the `Location` header, accepting only exactly `https://github.com/c4ssiopeia/tortotrack/releases/tag/vX.Y.Z`.

Both requests SHALL carry only the headers `Accept: application/vnd.github+json` and `User-Agent: tortotrack`, follow no redirects and time out after 10 seconds each and 15 seconds together. API responses above 64 KB SHALL be dropped; the body of the release page SHALL not be read. If both fail, the result SHALL be "unknown" with the reason of the first request.

#### Scenario: Newer tag
- **WHEN** the app is 0.6.1 and the tags are v0.6.1, v0.10.0 and v1.0.0-rc1
- **THEN** v0.10.0 is reported as available and no second request is sent

#### Scenario: Only the API is blocked
- **WHEN** the name api.github.com cannot be resolved and the release page redirects to the tag v0.7.0
- **THEN** v0.7.0 is used and no failure is reported

#### Scenario: Unexpected redirect
- **WHEN** the API request fails and the release page redirects anywhere but to a release tag of this repository
- **THEN** the target is not requested and the reason of the API request is reported

#### Scenario: Automatic check fails
- **WHEN** both requests of an automatic check fail
- **THEN** nothing is shown on Today

### Requirement: Manual check on About
The About page SHALL offer the automatic-check switch, the note "Optional: checks GitHub for a new version. No personal data is sent." and "Check for updates" with a result line: up to date, new version with Download, or the reason of the failure and what to do next. Below a failure a short technical code SHALL be shown in the muted text style as "Code: " and the code. The texts SHALL be:

- no connection, or a connection closed before the answer was complete: "No connection to GitHub. Check your internet and try again."
- timeout: "GitHub took too long to answer. Try again later."
- HTTP 403 or 429 with used-up limit headers: "GitHub's hourly limit is reached, so try again in an hour."
- TLS or certificate problem: "The secure connection to GitHub failed, so check your phone's date and time."
- any other HTTP status: "GitHub answered with an error. Try again later."
- anything else: "GitHub sent an unexpected answer. Try again later."

After the check the whole result SHALL be scrolled into view above the system navigation bar if it is not visible, for normal and large text. A visible result SHALL not move the page, and the selected tab SHALL not change.

#### Scenario: Offline
- **WHEN** the user taps "Check for updates" without network
- **THEN** the result says "No connection to GitHub. Check your internet and try again." with a code such as "Code: DNS 7"

#### Scenario: Request limit
- **WHEN** the API answers 403 with `x-ratelimit-remaining: 0` and the release page fails too
- **THEN** the result names the hourly limit with "Code: HTTP 403"

#### Scenario: Result below the fold
- **WHEN** the button is at the lower edge of the screen and the check ends
- **THEN** the page scrolls until text and code are visible

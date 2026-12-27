## 1. Update check
- [x] 1.1 `SemVer`, `newestReleaseTag` (defensive parsing, `^v\d+\.\d+\.\d+$`)
- [x] 1.2 `fetchTagsBody`: HttpClient, two headers, no redirects, 10 s, 64 KB
- [x] 1.3 `UpdateChecker`: setting (default off, E25 changed), 24 h throttle, dismiss

## 2. UI
- [x] 2.1 Today banner with Download and dismiss (wired only in the app shell)
- [x] 2.2 About: switch, privacy note, Check for updates + result line
- [x] 2.3 About: logo credit line

## 3. Android and docs
- [x] 3.1 INTERNET in the release manifest; backup rules unchanged
- [x] 3.2 Manifest/pubspec comments, CHANGELOG, release notes, security spec

## 4. Tests
- [x] 4.1 Unit: semver, tags (garbage, prerelease, empty, huge), throttle, setting off, local server (headers, cap, timeout, non-200)
- [x] 4.2 Widgets: banner shows/downloads/dismisses, About button states, switch
- [x] 4.3 Goldens about_* updated, today_update_banner_light/dark

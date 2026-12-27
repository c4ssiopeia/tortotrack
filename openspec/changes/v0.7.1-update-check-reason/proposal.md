## Why

"Check for updates" answered every problem with "Couldn't check. Try again later.",
so nobody could tell a missing connection from GitHub's request limit or a wrong
phone clock. It also depended on one address, `api.github.com`, which can fail while
github.com works.

## What Changes

- A failed check names its reason and what to do next, with a short technical code
  below in muted text (for example "Code: HTTP 403" or "Code: DNS 7").
- If the API request fails for any reason, the app asks
  `https://github.com/c4ssiopeia/tortotrack/releases/latest` once. It reads only the
  redirect target and accepts only a release tag page of this repository. The redirect
  is not followed.
- If both fail, the reason of the first request is shown.
- 10 s per request as before, 15 s for both together.
- The result is scrolled into view if it is below the fold, also with large text.
- Unchanged: the two request headers, the automatic check (silent, off by default),
  the privacy note.

## Impact

- Code: `lib/src/update_check.dart`, `lib/pages/about_screen.dart`; comment in the
  Android manifest.
- Tests: `test/update_check_test.dart`, `test/update_check_widgets_test.dart`.
- Privacy: the app may now also contact github.com, with the same two headers and no
  user, device or app data.
- No new dependency.

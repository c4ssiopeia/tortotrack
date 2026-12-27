# tortotrack 0.6.1 — tallies for past days

- **Forgot to tally yesterday? Fix it now.** Tap a day in the List: a sheet
  opens with that day's weight and tallies; + and − save at once.
- **A day starts at 3:00.** A late-night snack after midnight still counts for
  the evening. Today shows the date, and after midnight a short note says which
  day still counts.
- **Sweets and snacks:** tap the name to see what 150 kcal look like
  (a handful of chips, 20 gummy bears, 4–5 squares of chocolate, 4 butter
  biscuits).
- **New versions, if you want to know.** On About this app, "Check for
  updates" asks GitHub for the newest version number. Turn on "Check
  automatically once a day" and Today shows "tortotrack vX.Y.Z is available"
  with a Download link; × hides it for that version. The automatic check is
  **optional and off by default**.
- **Privacy:** for this the app now has the **internet permission** (and no
  other permission). The app makes no network request unless you turn the
  check on or tap the button; it only asks for the version number, nothing
  about you or your data is sent. Your data still stays on the phone and is
  still excluded from Android backup.
- **New app icon:** the turtle logo drawn by the app's owner; on Android 13+
  it also works as a themed icon.

# tortotrack 0.6.0 — Today, tallies and suggested limits

tortotrack 0.6.0 is the biggest update so far: a new start page, simple food
tallies with daily limits, suggested limits from your energy use, and a fresh
look in light and dark. Your weights from 0.5.x are kept.

## Highlights

- **New Today tab (start page).** Your trend sits in the turtle's shell with
  the change over 7 days and a mini line of the last 8 days. Enter today's
  weight by typing or with − / + in 0.1 steps (kg or lbs, dot or comma).
- **Tallies.** Tap + for each portion of Oil and spreads, Nuts and nut butter,
  or Sweets and snacks — plus up to two categories of your own (suggestions:
  Sugary drinks, Alcohol). Over the limit, the row changes colour; no pop-ups.
- **Suggested limits.** From your measured or estimated energy use and how
  much less you want to eat, the app suggests a daily target and tallies per
  category, with sources. Nothing changes until you press "Use these limits".
  If your trend moves by 5 kg or more, Today offers new limits.
- **List and Graph.** The List shows each day's tallies; the Graph keeps its
  chart, adds a short trend hint and "Days within limit, last 7 days".
- **Info pages.** "Why it works this way" (method, studies, health notice) and
  "About this app".
- **New look.** Light and dark theme, bundled fonts (Figtree, Bricolage
  Grotesque), four tabs with icons.
- **Tally CSV export** next to the existing weight export (simple and
  Fourmilab format).

## Privacy

- All data stays on your phone. No account, no cloud, no tracking.
- The app has **no internet permission**; links open in your browser.
  (Up to 0.6.0; 0.6.1 adds it for the optional update check only.)
- App data is **excluded from Android cloud backup and device transfer**.
  Use CSV export/import to move to a new phone.
- Exports contain only your weights or tallies: no name, e-mail, device data
  or export time. Age, sex and energy use are never exported.
- "Delete all data" now also removes tallies, your categories and energy
  inputs.

## Install and update

- Download the APK below on your Android phone (arm64) and open it. Allow
  your browser or file manager to **install unknown apps** when Android asks
  ("Allow from this source"), then tap Install.
- **Updating from 0.5.x:** install over the old version — do not uninstall
  first, that would delete your data. The update installs in place and keeps
  your weights; the new tally tables are created automatically.

## Known limitations

- Archived categories cannot be brought back in the app yet (no "unarchive"
  screen).
- The Android build was not tested on a physical device or emulator by the
  developer; testing was done with automated tests and the Linux build. Please
  report problems on GitHub.
- The turtle drawing and the app icon are placeholders; the owner's own
  drawings will replace them in a later version.

## Under the hood

- The Android build now uses Gradle 9.9 and the Android Gradle Plugin 9.3
  (no user-facing change).

## Who made it

Written by Claude (Anthropic's AI model) via Claude Code; ideas, requirements
and testing by c4ssiopeia. Licence: PolyForm Noncommercial 1.0.0.

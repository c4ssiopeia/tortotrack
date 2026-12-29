# Changelog

All notable changes to tortotrack will be documented here.
Versioning follows [Semantic Versioning](https://semver.org/): MAJOR.MINOR.PATCH

---

## [Planned]

Ideas for the next versions, without a release date.

- **Graph:** a taller chart.
- **Pounds (lbs):** smoother input with − / + and by keyboard.
- **Categories:** bring archived ones back.
- **Delete by date range.**
- **PDF export:** a monthly summary to share.
- **Before 1.0:** check whether the app can be offered on F-Droid.

---

## [0.7.2] - 2026-12-29

### Changed
- **Today:** the turtle is flatter and shows your trend weight, how much it
  changed in the last 7 days, and an arrow for the direction. On the first day,
  and when you start again after a break of more than 7 days, it shows only your
  "Starting weight". If your newest weight is more than 7 days old, no change is
  shown.
- **Today:** entering your weight is easier. Tap "Enter today's weight" and type
  only the digits, the app adds the decimal point. To change it, use − and + or
  tap the number; to remove it, empty the field. "Undo" takes back a mistake.
- **Graph:** for the current month, the weekly change is now the real change of
  the last 7 days, the same number as on Today. It is no longer projected from
  one or two days.
- **Graph:** "Days on target" shows the full category names.
- Category names can have up to 36 characters (was 24). A name that is too long
  for its line on Today scrolls through once.
- **Day sheet:** "Delete" is now at the top right, with a bin icon.
- **Check for updates:** if the phone has no connection, Android users get a
  short explanation and a button that opens the app's network settings.
- When adding a category, Cappuccino is no longer suggested. Categories you
  already have stay as they are.
- **Settings:** "Why it works this way" and "About this app" are now together at
  the bottom, under "Help and info". "Suggested limits" is only on Today, where
  it already was.
- **Linux:** the window opens in the size of a phone.
- Building from source: the app starts empty. Example data is only added in
  debug builds with `--dart-define=DEMO_DATA=true`.

### Removed
- **Graph:** the text below the chart that commented on your trend.

### Fixed
- **Graph:** after a break of more than a week, the app could say that your
  trend was rising although it was falling. The month's change no longer
  compares across such a break either.
- **Graph:** the squares in "Days on target" line up again.
- The number in the weight field stands on the same line as its unit. On Linux
  it was clearly too low. The same goes for the numbers in "Suggested limits".

---

## [0.7.1] - 2026-12-27

### Changed
- **Limits:** green as long as you are within the limit, a check only when it is
  exactly used up, red above it.
- **Goals:** what is still missing is outlined in red; green with a check once
  the goal is reached. The Graph card marks a missed goal in red too.
- Up to 42 tallies per category and day (was 99). Higher counts that are already
  saved stay as they are.
- **Check for updates** now says why it failed and what to do next, and shows a
  short code. If GitHub's version list cannot be reached, it asks the release
  page instead.
- The result of the update check scrolls into view.
- README: larger screenshots, all in dark mode.

### Fixed
- Day sheet: the buttons no longer move after the first tap on an empty day, so
  a quick second tap counts for the same category.
- With large system text, tally rows keep their height while you count, and
  long units get a third line.

---

## [0.7.0] - 2026-12-27

### Added
- Cappuccino (150 ml) as a suggested category, with a limit of 1 a day
  (≈ 80 kcal with barista oat milk or whole milk).
- Each category can be a limit (at most), a goal (at least) or just a count.
- Suggested limits support gaining weight (Eat more by).

### Changed
- **New app icon:** the owner's new logo, the shell from above as a clock face
  (Android, themed icon and Linux).
- Lose, maintain or gain is set only in Settings.
- More than five categories are allowed; five stays the recommendation.
- Daily numbers go up to 20.
- After switching a category to a goal, earlier days without a tally are judged
  by the new goal (intended).
- Tally CSV: new last column `kind` (limit, goal or count).
- The Graph card "Days within limit" is now called "Days on target".
- The database is upgraded to version 3; existing data is kept. From now on the
  app refuses data saved by a newer version instead of damaging it (v0.6.1 does
  not: do not go back to it after the update).
- APKs are now published on the GitHub Releases page instead of the
  `releases/` folder; the update check's "Download" opens the latest release.
- README: four screenshots with example data.
- Delete a day from its day sheet instead of swiping: "Delete…" at the bottom
  left, with a choice of weight only or weight and tallies. A horizontal swipe
  in the List now always switches tabs.
- The calorie deficit and daily use are no longer capped; only negative values
  are refused (the target never goes below 0). A target below your basal
  metabolic rate, or below 1200 kcal if that is unknown, shows a neutral note
  that blocks nothing.
- New Today icon: a sunrise instead of the turtle.

### Fixed
- Past days: if you remove the last tally of a category with − and add it again
  with + before closing the day, it keeps the limit or goal of that day.
- "Use these limits" no longer changes archived categories.
- Suggested limits: a number you are typing is saved when the app goes to the
  background.
- Suggested limits: "Weight back then" is no longer slightly changed by rounding
  when you change something else on the page, most noticeably in pounds (lbs).

### Removed
- Removed the unused Windows, macOS and web project folders.

---

## [0.6.1] - 2026-12-26

### Added
- **Update check** (owner request, decision E25): the app asks the public
  GitHub tags API (`api.github.com/repos/c4ssiopeia/tortotrack/tags`) whether a
  newer `vX.Y.Z` tag exists. **Optional and off by default:** the app makes no
  network request unless the user turns on "Check automatically once a day"
  (About page; then at most once per 24 h on app start) or taps the button;
  plus a "Check for updates" button with a result line on About. A newer
  version shows a banner on Today ("tortotrack vX.Y.Z is available",
  Download opens the repo's `releases/` folder in the browser, × hides it for
  that version). One GET with only `Accept` and `User-Agent: tortotrack`
  headers, no redirects, 10 s timeout, 64 KB cap, dart:io HttpClient (no new
  dependency); every error is a silent "couldn't check".
- About: logo credit "Logo: CosmicMara (drawn by the app's owner)".
- **App icon from the owner's logo** (Android + Linux): the hand-drawn turtle,
  centred on the clock-hand pivot dot, replaces the Flutter default. Android
  uses an adaptive icon (`#20201F` background, logo in the 66 dp safe zone)
  plus a monochrome layer, so Android 13+ themed icons show a white turtle
  silhouette. Generated by `tools/make_icons.py`.

### Fixed
- **Settings navigation:** leaving the Settings tab while a sub-page is open
  and coming back now shows the Settings root page again.
- **Tallies for past days** (owner feedback, decision E22): tapping a day in
  the List (today or a past day; future days are not listed) opens a day sheet
  with that day's weight (20–500 kg, ± 0.05, errors shown in the sheet) and one
  tally row per active category; changes save at once and the List row updates
  live. An archived category is shown (and editable) only on days that have its
  tallies; the database now accepts tallies for archived categories on past
  days, never today. A tally added later for a past day stores the CURRENT
  limit as that day's limit, since the limit of back then is unknown.
  Swipe-to-delete of weights is unchanged. (`lib/widgets/day_sheet.dart`)

### Changed
- **Privacy:** the Android release build now requests the **INTERNET
  permission** (its only permission), used solely by the optional update check (off by default). Nothing
  about the user, the device or the data is sent. About says: "Your data never
  leaves your phone. The only internet use is this optional check for a new
  version on GitHub — no personal data is sent." No Android backup (`allowBackup="false"`, data-extraction rules)
  is unchanged. Earlier entries below that say "no internet permission" were
  true up to 0.6.0.
- **A day starts at 03:00** (decision E23): 00:00–02:59 still count as the
  previous day for Today (weight and tallies), the List's "today" and
  future-day guard, days within limit, the start month and the month picker
  (`lib/src/logical_day.dart`, `dayStartHour = 3`). Today shows the date of
  the day and, after midnight, "Still counts as … — the new day starts at
  3:00"; it re-checks the day at midnight and 03:00 and when the app returns.
  The List says "Today · …" for the current day. The Why page explains the rule.
- **Sweets and snacks: what 150 kcal look like** (decision E24): its info view
  shows a hint box with four examples (chips, gummy bears, chocolate, butter
  biscuits) and "Pack says kcal? Divide by 150." Built from code,
  so existing installs get it; custom categories keep their own note.
- **Design polish:** List rows and the tappable category names (Today, day
  sheet) end in a chevron icon instead of the "›" character; the
  after-midnight hint box is 32 dp high (8-pt grid).

---

## [0.6.0] - 2026-12-26

Today, tallies and suggested limits: a new start page with the trend in a turtle
shell and today's weight, simple food tallies with daily limits, suggested limits
from your energy use, info pages and a new light/dark look. Weights from 0.5.4 are
kept. Privacy: no internet permission, no Android backup, anonymous exports.

### Added (package A `tally-data`, data layer only — no UI yet)
- **Database version 2** (`lib/database/schema.dart`): new tables `categories`
  and `tally_entries`. Updating from v0.5.4 runs `onUpgrade`; weight entries
  are untouched (covered by a migration test on a real v1 database).
- **Three fixed categories** seeded on install/upgrade: Oil and spreads
  (1 tbsp, limit 3), Nuts and nut butter (25 g, limit 1), Sweets and snacks
  (150 kcal, limit 1). 3/1/1 is what the formula gives for a typical
  ~2000 kcal target; it applies until "Use these limits" is pressed.
- **Suggestions and info texts** (`lib/src/tally_presets.dart`): Sugary drinks,
  Alcohol (limit 0), kcal per tally.
- **Tally repository** on `AppDatabase`: categories (max 5 active, validated
  name/unit/limit, archive keeps history), +/− tallies (never below 0, daily
  limit snapshot), days within limit (a day with a weight or a tally counts
  if no category is over its limit; days with neither do not count).
- **Suggested-limits maths** (`lib/src/limits.dart`), incl. the acceptance
  example 2500 kcal / 80 kg / trend 75 kg → 2025 kcal → 3/1/1, the
  "new limits at 5 kg" check and plateau detection.
- **Energy inputs** stored only on the device (`lib/src/energy_prefs.dart`),
  never exported.
- **Tally CSV export** (`lib/src/tally_csv.dart`): `date,category,unit,limit,count`,
  quoted per RFC 4180, cells starting with `= + - @` neutralised.

### Changed
- **"Delete all data"** now also deletes tallies, categories (defaults come
  back) and energy inputs.
- **Fourmilab export is anonymous**: the Epoch is the newest entry date at
  midnight instead of the export time; the diet plan line carries no
  personal values (only zeros and the format flag).
- **CSV import is stricter**: files over 2 MB or 50 000 lines are refused with
  a message; rows with impossible dates or weights outside 20–500 kg are skipped.

### App shell and theme (package B, `app-shell-theme`)
- **New look from the v0.6 mockup.** Light and dark theme built from the
  Lastenheft colour table (warm grey background, dark brown/charcoal app bar,
  gold accent in dark mode). Screens read the colours by role through a
  `TortoColors` theme extension (`lib/src/theme.dart`), so light/dark stay
  consistent. The Light/Dark/System picker works as before.
- **Bundled fonts:** Figtree (body text) and Bricolage Grotesque (headings),
  both SIL Open Font License 1.1, shipped inside the app (no download; the app
  has no internet access). Font licences are registered with Flutter's
  LicenseRegistry (shown on the licence page reachable from About).
- **Four tabs with icon and label:** Today | List | Graph | Settings; the new
  Today tab is the start page (placeholder until the Today screen lands). The
  selected tab is underlined in gold.
- **Trend colours in the list** now use the new "toward / away from goal"
  colours. The graph keeps its existing colours on purpose.

### Today screen (package C, `today-screen`)
- **Today is the new start page.** A turtle shows your trend in its shell,
  the change against 7 days ago and a small line of the last 8 days. The turtle is a placeholder
  drawing in one file (`lib/widgets/turtle_shell.dart`) so the owner's own
  drawing can replace it later.
- **Weight today:** type the weight or use − / + (0.05 steps, kg or lbs, dot
  or comma). The field stays empty until you enter something today; − / +
  on an empty field start from your last weight. Clearing the field does
  not delete the entry (that stays in the List tab).
- **Tallies:** one row per category with dots and "1 of 3 × 1 tbsp";
  − never goes below 0. Over the limit the dots and text change colour and
  the number shows how far over, without any pop-up.
- **Add / edit categories** in a sheet: suggestions Sugary drinks and
  Alcohol with common sizes, name (max 24), unit (max 12), "At most 0–8 a
  day" or "Just count", and an optional info text for your own categories.
  Tap a name to see what one tally is (examples, approx. kcal), rename it,
  change the limit or archive it after a confirmation (past tallies are
  kept). At most 5 categories can be active; "Add category" then explains
  why it is disabled.
- **Known limitation:** archived categories cannot be brought back from the
  app yet.
- **Accessibility:** every − / + has a spoken label (e.g. "Oil and spreads:
  add tally") and a touch area of at least 48 × 48 px.
- **Owner playtest — weight step 0.05 (decision E19):** − / + on "Weight
  today" now change the weight by 0.05 kg or lbs instead of 0.1, because the
  owner's scale measures in 0.05 steps. The step lives in one constant
  (`weightStepHundredths` in `lib/widgets/weight_today_card.dart`); stepping
  stays exact in hundredths, spoken labels say "by 0.05". Lastenheft updated.
- **Owner playtest — same tally text for every limit:** a category with
  limit 0 (e.g. Alcohol) now reads like the others: "0 of 0 × 500 ml beer",
  over the limit "1 of 0 × 500 ml beer" in the over-limit colour (was "None
  so far, goal is 0"). "Just count" categories read "2 × 250 ml · no limit".
  Rows without dots start the text at the name's left edge. List and Graph
  already treat limit 0 the same way (any tally is over); tests now cover it.

### Limits and info (package D, `limits-and-info`)
- **Suggested limits page** (Settings → Suggested limits): energy use as
  "My value" (measured kcal + weight back then) or "Estimate" (age, formula,
  activity), goal Lose/Maintain, "Eat less by" stepper (50 kcal steps, 100 up
  to 600 kcal or 25 % of use). Shows the daily target, tallies and grams per
  category with source links. Inputs are range-checked (1200–6000 kcal,
  30–300 kg, age 18–100) and stay on the device. **Nothing changes until
  "Use these limits"**; the limits stay editable afterwards.
- **New-limits hint:** if the trend moved 5 kg or more since the limits were
  set, the page says so (and `shouldOfferNewLimits()` lets Today show a hint).
  Limits are never changed silently.
- **"Why it works this way"** page: method, studies, sources and a health
  notice.
- **"About this app"** page: written by Claude (Anthropic's AI model, using
  Claude Code); ideas, requirements and testing by the project owner
  (GitHub: c4ssiopeia). Version, licence (PolyForm Noncommercial 1.0.0),
  source link, "No cloud, no tracking", and the licences page (bundled fonts).
- **Settings in the new look**: cards for limits/info, App (goal, appearance,
  units, decimal separator) and Your data. Sub-pages open inside the Settings
  tab with "Back to settings". Export/share/import moved to its own page and
  work as before. The "Delete all data" dialog now lists everything it deletes
  (weights, tallies, categories, energy inputs). The disabled "coming soon"
  entries (PDF, delete by range) are no longer shown.
- **Links open only in your browser** (new dependency `url_launcher`, https
  links only). The app still has no internet permission.
- **Tallies as CSV**: Settings → Export, share, import now also offers
  "Export tallies as CSV" and "Share tallies CSV" (file
  `tortotrack-tallies-YYYY-MM-DD.csv`). The weight CSV is unchanged.
- **Plausibility check**: if "My value" adjusted to your trend ends up below
  1000 or above 6000 kcal, the page asks you to check both numbers instead of
  suggesting limits.
- `pubspec.lock` is now committed so builds use the exact same package versions.

### List and graph (package E, `list-graph-update`)
- **List shows the day's tallies** as short text under the date, e.g.
  "Oil 2 · Nuts 1"; a category above its limit that day reads "Sweets 2, over"
  in the over-limit colour, days without tallies say "No tallies".
- **No more "+" in the List** (and no floating add button): new weights are
  entered on Today. Tapping a row still edits its weight (also fills a missed
  past day), swiping left still deletes after a confirmation.
- **List and month header restyled** to the mockup: 64 px rows, weekend rows
  on the page colour, theme colours for text and trend.
- **Graph: drop lines now sit behind the weight dots** (they used to be drawn
  over them). Chart layout and colours are otherwise unchanged.
- **Graph: trend hint** below the chart ("Your trend is still falling. Nothing
  to change right now." and variants). After 3 weeks with less than 0.2 kg of
  trend change it suggests eating about 100 kcal less a day and links to
  Settings (Suggested limits).
- **Graph: "Days within limit, last 7 days"** — one row per category with a
  limit: 7 marks (filled = within, orange outline = over, grey = nothing
  logged) and "x of 7". Days without any weight or tally never count. The
  card uses the same short names as the List ("Oil", "Nuts", "Sweets").
- **Graph: no stale advice** — if the newest weight is more than 7 days old,
  the hint asks to weigh in again instead of describing an old trend.
- **List: weight check when editing** — only 20–500 kg (or the lbs
  equivalent) is accepted, so typos like "8.5" or "815" are caught.

### Security and release (package F, `security-release`)
- **Today → Suggested limits:** the link on Today now opens the real page
  ("Back to today" returns). When your trend moved 5 kg or more since the
  limits were set, Today shows a small hint "Your weight changed by 5 kg or
  more — get new limits?" that opens the page. Limits never change by
  themselves.
- **No Android backup (D5):** app data is excluded from Google cloud backup
  and from device-to-device transfer (`allowBackup`, `fullBackupContent`,
  `dataExtractionRules` for Android 12+). Move data with CSV export/import.
  The release build still has no internet permission; only debug/profile
  builds keep it for the Flutter developer tools.
- **Security check of the code:** all database queries use parameters, CSV
  text cells are quoted and protected against formulas, links open only as
  https in the browser. New: the database itself refuses invalid dates and
  weights outside 20–500 kg; the List edit field is limited to 8 characters.
- **Review fixes:** the Today hint uses a new documented colour pair
  (`TortoColors.hint`, Lastenheft row "Hinweis"), an info icon and a "Get new
  limits" cue; the Export page has "Weights" / "Tallies" section titles; the
  backup rules also exclude device-encrypted storage; CSV import writes all
  rows in one transaction (all-or-nothing, one screen refresh).
- **Build:** Android build on Gradle 9.9 / AGP 9.3 (no user-facing change).
- **Version 0.6.0+12**; a test makes sure About shows the same version as
  `pubspec.yaml`.
- **Docs:** README rewritten for 0.6 (screens, privacy, install from GitHub
  Releases, Linux build, licence, authorship), release notes in
  `docs/v0.6/RELEASE_NOTES.md`.

---

## [0.5.4] - 2026-07-18

### Fixed
- **Sharing the CSV directly to Nextcloud produced an empty file.** Root
  cause (confirmed against Android's own SAF documentation and the
  `file_picker` issue tracker): `file_picker`'s "Save As" write happens
  synchronously on the app's main thread, which is fine for local storage
  but unreliable once the other end of that write is a network upload —
  Android can cut it short with no error. Added a separate **Share CSV**
  option that hands the file to another app via Android's standard share
  mechanism (`share_plus`) instead, which is built for exactly this and
  doesn't have the problem. "Export as CSV" (Save As, for local folders)
  is unchanged and still works as before.

### Changed
- **Number format setting redesigned** — the decimal-separator toggle used
  to show only "90.00" / "90,00" as button labels, which wasn't clear on
  its own. Now the buttons are labelled "Dot" / "Comma" with a live
  "Example: 90.00 kg" preview underneath.

---

## [0.5.3] - 2026-07-18

### Fixed
- **Weights now consistently show 2 decimal places everywhere** — table
  entries, trend labels, interpolated estimates, the edit-entry dialog, and
  the graph (axis labels, tooltip, monthly change summary). Previously most
  of these rounded to 1 decimal, including the box shown when reopening an
  existing entry — which meant re-saving an entry silently dropped its
  second decimal digit. That's what caused the "second decimal disappears"
  and the empty-looking export: not the export code, a display bug that fed
  back into what got saved.

### Added
- **Settings → Number format**: choose whether numbers display with a dot
  (`90.00`) or a comma (`90,00`). Display only — CSV export always uses a
  dot so exported files stay readable by Import and other tools.

---

## [0.5.2] - 2026-07-18

### Fixed
- **CSV export could save an empty file** when sharing directly to a
  cloud-backed destination (e.g. Nextcloud) instead of local storage. Root
  cause: the `file_picker` library's Android code didn't reliably close the
  output stream on every path, so some document providers never received the
  written bytes. Fixed by updating `file_picker` (8.3.7 → 10.3.10), whose
  rewritten Android implementation guarantees the stream is closed correctly.

### Changed
- **Release signing** — release APKs were being signed with Flutter's local
  debug key (a per-machine key never meant for distribution), which made
  Android treat every new build as coming from an unknown source and refuse
  in-place updates. Added a dedicated, permanent release keystore (stored
  outside the repo) so every future release shares one signature and
  installs as a normal update. Note: this specific build still requires one
  manual uninstall since the signing key changed — every release after this
  one updates in place.

---

## [0.5.1] - 2026-07-18

### Fixed
- **CSV export now lets you choose where to save** — previously the file was
  written silently into the app's private storage folder, which isn't visible
  in a normal file manager. Export now opens a native "Save As" dialog (via
  `file_picker`) so you pick the folder and filename yourself, same as Import
  already worked.
- **Table: interpolated estimate now shows two decimal places** (`~X.XX kg`)
  instead of one, to distinguish it more clearly from real entered weights
  (which stay at one decimal, matching what a scale reports).

---

## [0.5.0] - 2026-07-01

### Added
- **Table: interpolated estimates** — empty days that fall inside a short gap
  between two real entries now show `~X.X kg` (italic) in the table row
  trailing area. This is the same linearly interpolated weight value the EMA
  engine uses internally; no new calculation, just surfaced for visibility.
  Tapping the row still opens the add-weight dialog as before.
- **Theme: Light / Dark / System picker** in Settings, replacing the old
  dark-mode switch. System is the new default on first install. Existing users
  who had dark mode set are migrated automatically; everyone else lands on System.
- **Goal: Lose / Maintain / Gain** selector in Settings. Colors the trend value
  in the table and the vertical drop-lines in the graph to show whether the
  trend is moving in the right direction: green = good, red = bad, amber = moving
  but Maintain goal active. The measured weight values are never colored.

### Changed
- `calculateTrendWithEstimates` is the new primary EMA function, returning a
  Dart 3 record `({trend, estimates})`. `calculateTrend` is now a thin wrapper
  that delegates to it — all callers continue to work unchanged.

---

## [0.4.1] - 2026-07-01

### Fixed
- **EMA restart broken by DST** — `calculateTrend` now parses date strings as UTC internally for gap arithmetic. The dates stored in the database are pure calendar labels (YYYY-MM-DD) with no time or timezone. Parsing them as local midnight meant that on the day clocks spring forward (e.g. last Sunday of March in Europe), a gap of 8 calendar days measured only 7 h 23 h in local wall time, so `inDays` returned 7 instead of 8 and the restart never triggered. Using UTC makes the calendar-day count exact for every timezone and DST rule worldwide.

### Changed
- Clarified `calculateTrend` comment: a gap > 7 days resets the EMA to the new measured weight (same as the first-ever entry), so the orange trend line starts at exactly the blue dot's value after a long break.

### Tests
- Added test: gap spanning the 2024 European DST spring-forward (2024-03-31 → 2024-04-08, 8 calendar days) must trigger a restart.
- Added test: gap longer than `maxGapDays` restarts the trend at the measured weight; gap days are absent from the result map.

---

## [0.4.0] - 2026-07-01

### Added
- **CSV Import** — tap "Import from CSV" in Settings to load a file via a native file chooser dialog. The format is detected automatically: tortotrack's own simple format (`date,weight_kg`) and the **Fourmilab Hacker's Diet** export format are both supported. Days with no measurement in the Fourmilab format are silently skipped. Fourmilab files that track weight in pounds are converted to kg on import.
- **Fourmilab export format** — the Settings screen now shows a segmented toggle ("Simple" / "Fourmilab") that selects the export format. The Fourmilab export reproduces the full monthly-block structure with `Epoch`, `User`, `Preferences`, `Diet-Plan` headers and correct `StartTrend` EMA values so the file can be re-imported into the Hacker's Diet online tool.
- **Linux desktop build** — added `sqflite_common_ffi` so SQLite works on Linux via the system `libsqlite3` (no bundled native library). Database stored in `~/.local/share/tortotrack/`. Linux binary renamed from `weighttracker_app` to `tortotrack`.
- **Anforderungskatalog** folder added to the repo (`Anforderungskatalog/`) containing the Fourmilab reference export (`hackdiet_db.csv`) and the UI wireframe sketch (`sketch-weighttracking.png`).

### Changed
- `SettingsScreen` converted from `StatelessWidget` to `StatefulWidget` to hold the export format preference (persisted in `shared_preferences`).
- Export filename now includes a format tag: `tortotrack_simple_YYYYMMDD_HHmmss.csv` or `tortotrack_fourmilab_YYYYMMDD_HHmmss.csv`.
- CSV import/export logic extracted to `lib/src/csv_io.dart` to keep the settings screen clean.

---

## [0.3.1] - 2026-06-30

### Fixed
- **Replaced Drift + sqlite3_flutter_libs with sqflite** — the previous setup bundled a compiled native SQLite `.so` library which crashed on startup on some Android devices before any Dart code ran (and therefore couldn't be caught or displayed). The app now uses Android's own built-in SQLite via `sqflite`, which is battle-tested on billions of devices and requires no native library bundling.
- **Pinned `shared_preferences_android` to `<2.4.0`** — version 2.4.x switched to AndroidX DataStore as its storage backend, which bundles `libdatastore_shared_counter.so`. This third-party native library was causing startup crashes on some devices. The 2.3.4 version uses the plain Android SharedPreferences API with no native code.
- **Pinned `path_provider_android` to `<2.3.0`** — version 2.3.x pulls in the experimental `jni` Dart package which crashes at native startup on some devices.
- **Changed Android `applicationId` from `com.example.tortotrack` to `app.tortotrack`** — the `com.example.*` namespace is a reserved development prefix that OEM Android security layers (MIUI on Xiaomi, Samsung Knox, etc.) silently kill at launch with no error message. This was the root cause of the "app installs but immediately crashes with no error screen" behavior.
- The APK now contains **only** `libflutter.so` and `libapp.so` — no third-party bundled native libraries whatsoever.
- Dropped 37 transitive Dart packages (Drift, drift_dev, build_runner, analyzer, …); the dependency tree is now much simpler.
- Added one-shot silent database migration: on first launch after this update, the database file is automatically moved from the old location (`getApplicationSupportDirectory`) to the new sqflite path (`getDatabasesPath`), preserving any existing data.
- Crash screen now ensures Flutter bindings are initialised before calling `runApp`, preventing a secondary crash if the error happened very early in startup.

---

## [0.3.0] - 2026-06-30

### Added
- **Table screen** redesigned: month navigation (< >), all days of the month shown, empty past days tappable to add missed entries, future days greyed out
- **Weekend highlighting** — Saturday/Sunday rows use a grey background (theme-aware)
- **Swipe to delete** entries with confirmation dialog
- **Trend value** shown inline in each table row (date · trend · weight), colour-coded orange
- **Graph screen** with `fl_chart` line chart: actual weight (blue dots) + Hacker's Diet EMA trend (orange curve), month navigation, rate-of-loss summary, theme-adaptive colours, touch tooltips
- **Settings screen**: dark mode toggle, kg/lbs display toggle, CSV export (saves to Documents), placeholders for CSV import / PDF export / delete by date range
- **Dark mode** support throughout; preference persisted via `shared_preferences`
- **kg/lbs toggle**: display converts everywhere (table, graph, dialogs); storage always in kg
- `MonthHeader` extracted as shared widget used by both Table and Graph screens
- Seed data function (inserts 10 dummy entries on first launch if database is empty)

### Changed
- Database: added `deleteEntry`, `watchEntriesForMonth`, `watchEntriesForMonth` stream, `seedDummyData`
- `main()` now async; loads theme and unit preferences before `runApp`

---

## [0.2.0] - 2026-06-29

### Added
- Unit tests for `calculateTrend`, `dateToString`, `stringToDate` (9 tests, all passing)
- Development setup: Flutter SDK 3.44.4 usable from the build environment with a shared package cache
- Generated `database.g.dart` via build_runner (Drift code generation)
- `watchAllEntries()` stream on `AppDatabase` — emits on every table change
- Global `db` singleton in `database.dart` shared across all screens
- `TableScreen` wired to the database: entries load via `StreamBuilder`, new weights saved via `upsertEntry`
- Entries displayed as a scrollable list, newest first, formatted date + weight in kg
- App title fixed from placeholder to "tortotrack"

---

## [0.1.0] - 2026-06-29

### Added
- Initial Flutter project structure with 3 tabs: Table, Graph, Settings
- Weight input dialog with number validation (accepts `.` and `,` as decimal separator)
- Color palette (`app_colors.dart`)
- Project renamed from `weighttracker_app` to `tortotrack`
- PolyForm Noncommercial License 1.0.0
- README with project description, Hacker's Diet formula, and AI disclaimer
- CHANGELOG

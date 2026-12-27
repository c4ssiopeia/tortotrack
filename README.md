# tortotrack

A small, private weight and habit tracker for Android, inspired by
John Walker's [The Hacker's Diet](https://www.fourmilab.ch/hackdiet/).
Weigh yourself in the morning, let the trend line filter out the daily noise,
and keep a simple tally of the few foods that matter most.

Version 0.7.0

## What the app does

- **Trend instead of noise.** Your daily weight jumps around by a kilo or more
  because of water and food. tortotrack shows the smoothed trend (an
  exponential moving average, see below), which is what really changes.
- **Tallies instead of calorie counting.** Three fixed categories (Oil and
  spreads, 1 tbsp; Nuts and nut butter, 25 g; Sweets and snacks, 150 kcal)
  plus your own (for example Sugary drinks, Alcohol or Cappuccino). You tap
  "+" when you eat one portion. Each category can be a limit (at most), a goal
  (at least) or just a count. We recommend up to five, so it stays simple.
- **Suggested limits.** From your energy use (your own measured value or an
  estimate from age and activity) and how much less or more you want to eat,
  the app suggests daily numbers. If you want to gain weight, the ones for oil
  and nuts are goals. Nothing changes until you press "Use these limits".
  When your trend moves by 5 kg or more, Today offers new limits. It never
  changes them on its own.

## Screens

All values are example data.

| Today | List | Graph | Suggested limits |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/today.png" width="200" alt="Today: trend, weight and tallies on one page"> | <img src="docs/screenshots/list.png" width="200" alt="List: weight, trend and tallies per day"> | <img src="docs/screenshots/graph.png" width="200" alt="Graph: weights and trend line of a month"> | <img src="docs/screenshots/limits.png" width="200" alt="Suggested limits: daily target and tallies"> |

### The trend formula

```
T_today = T_yesterday + 0.1 × (W_today − T_yesterday)
```

`T` is the trend, `W` the weight you measured. Each day the trend moves 10 %
of the way toward today's weight. Missing days are bridged in the calculation
only; no invented weights are stored.

## Privacy

- **Local only.** Weights, tallies and your energy inputs are stored in a
  database on the device. There is no account, no cloud, no tracking and no
  analytics.
- **Your data never leaves your phone.** The only internet use is an optional
  check for a new version on GitHub. It is off by default and sends no personal
  data; turn it on (or check by hand) in *About*.
  Links on the info pages (sources, licence) open in your browser.
- **No Android backup.** App data is excluded from Google's cloud backup and
  from device-to-device transfer, because it is health data. To move to a new
  phone, export a CSV and import it there.
- **Export is yours.** Weights export as simple CSV (`date,weight_kg`) or in
  the Fourmilab Hacker's Diet format; tallies as a separate CSV. Exports
  contain no name, e-mail, device data or export time. Your age, sex and
  energy use are never exported.
- **Delete all data** in Settings removes weights, tallies, your own
  categories and the energy inputs.

## Install on Android

1. On your phone, open the
   [latest release](https://github.com/c4ssiopeia/tortotrack/releases/latest)
   and tap the `.apk` file under **Assets** (it fits every modern 64-bit phone).
2. Tap the downloaded file. Android asks whether your browser (or file
   manager) may install unknown apps: open its settings, turn on **"Allow from
   this source"**, then go back and tap **Install**. This is needed for every
   app that does not come from the Play Store. You can turn the setting off
   again afterwards.
3. **Updates install in place:** download the newer APK and install it the
   same way. Android replaces the app and keeps your data, because every
   release is signed with the same key. Do not uninstall first, because
   uninstalling deletes your data.

## Build it yourself

Requires the [Flutter](https://flutter.dev) SDK. Flutter is very platform flexible. So feel free to use your own AI agent to build the iOS version of this app. 

```bash
git clone https://github.com/c4ssiopeia/tortotrack.git
cd tortotrack
flutter pub get
flutter test             # unit and widget tests
flutter run              # on a connected device or the desktop
```

- **Android APK:** `flutter build apk --release` (needs your own signing key;
  see the Flutter docs on app signing).
  The Android build uses Gradle 9.9 and the Android Gradle Plugin 9.3
  (build tooling only, no change for users).

## Licence

[PolyForm Noncommercial License 1.0.0](LICENSE): free to use, study, change
and share for non-commercial purposes. The bundled fonts (Figtree, Bricolage
Grotesque) are under the SIL Open Font License 1.1.

## Who made it

The code of tortotrack was written by **Claude** (Anthropic's AI model),
working through **Claude Code**. The ideas, requirements, design decisions
and testing come from the project owner,
[c4ssiopeia](https://github.com/c4ssiopeia).

tortotrack is not medical advice. Talk to a doctor before big changes to how
you eat, especially with a health condition.

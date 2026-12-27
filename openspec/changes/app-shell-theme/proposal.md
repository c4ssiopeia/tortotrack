## Why

v0.6.0 gets a new look (Lastenheft "Farben", mockups in `docs/v0.6/mockup/`) and a
new start tab "Today". All later UI packages (C, D, E) need one shared theme with
semantic colours and the bundled fonts, plus the four-tab shell to plug into.

## What Changes

- Bundle Bricolage Grotesque (headings) and Figtree (body) as font assets (SIL OFL 1.1,
  licence files next to the fonts). No runtime font download.
- New `lib/src/theme.dart`: light + dark `ThemeData` built from the Lastenheft colour
  table, plus a `TortoColors` `ThemeExtension` for semantic colours (shell, tally
  in/over limit, trend line, toward/away from goal, ...).
- App shell: dark app bar "tortotrack" and four tabs Today | List | Graph | Settings,
  each with an icon ported from the mockup SVG and a text label; the selected tab has
  a 3 px #E0B75C underline. Today is the start tab (placeholder screen until package C).
- `goalColor()` uses the Lastenheft "toward / away from goal" colours. The graph keeps
  its existing chart colours (owner override 1) via `chartGoalColor()`.
- Golden test of the shell in light and dark at 390×844.

## Impact

- Code: `lib/main.dart`, `lib/src/theme.dart`, `lib/widgets/nav_icons.dart`,
  `lib/pages/today_screen.dart` (placeholder), `lib/pages/graph_screen.dart` (one call
  renamed), `pubspec.yaml`, `assets/fonts/*`, `test/goldens/*`.
- No data or database changes. Theme picker (Light/Dark/System) unchanged.

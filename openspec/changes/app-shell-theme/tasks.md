## 1. Fonts

- [x] 1.1 Download Bricolage Grotesque + Figtree from google/fonts (ofl/) with OFL.txt
- [x] 1.2 Register both families in `pubspec.yaml`

## 2. Theme

- [x] 2.1 `TortoColors` ThemeExtension with light/dark palettes from the Lastenheft
- [x] 2.2 `buildTheme(Brightness)` for light and dark `ThemeData` (Figtree body, Bricolage headings)
- [x] 2.3 `goalColor()` uses toward/away colours; graph keeps old colours via `chartGoalColor()`

## 3. Shell

- [x] 3.1 Nav icons as `CustomPainter`s ported from the mockup SVG paths
- [x] 3.2 Four tabs with icon + label, Today first and selected at start, 3 px underline
- [x] 3.3 Placeholder `TodayScreen`

## 4. Verification

- [x] 4.1 Golden test light + dark 390×844 with real fonts
- [x] 4.2 `flutter analyze` clean, `flutter test` green

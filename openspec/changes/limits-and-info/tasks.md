## 1. Dependencies

- [x] 1.1 Add `url_launcher`; Android `<queries>` for VIEW https

## 2. Info pages

- [x] 2.1 External link helper (browser only, https only, snackbar on failure)
- [x] 2.2 "Why it works this way" page with mockup texts, sources, health notice
- [x] 2.3 "About this app" page (owner override 4) incl. licences page

## 3. Suggested limits

- [x] 3.1 `LimitsForm`: validation (kcal 1200–6000, any value above 0 since v0.7; weight 30–300 kg, age 18–100), maths via `lib/src/limits.dart`
- [x] 3.2 Page per mockup; nothing applied before "Use these limits"; inputs saved via `EnergyPrefs`
- [x] 3.3 5 kg hint on the page and `shouldOfferNewLimits()` for Today

## 4. Settings

- [x] 4.1 Restyle per mockup; entries Suggested limits, Why, About; nested navigator
- [x] 4.2 Delete-all dialog names all deleted data
- [x] 4.3 Export/share/import, theme, units, number format keep working

## 5. Verification

- [x] 5.1 Unit + widget tests; goldens light + dark 390×844
- [x] 5.2 `flutter analyze` clean, `flutter test` green

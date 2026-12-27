## 1. Integration

- [x] 1.1 Wire Today → Suggested limits (`openSuggestedLimits` in `lib/main.dart`), remove placeholder
- [x] 1.2 5 kg hint on Today via `shouldOfferNewLimits()`; re-check on weight change, resume, page close
- [x] 1.3 Widget tests + golden `today_hint_*`

## 2. Android security

- [x] 2.1 No INTERNET in the release manifest; comments in debug/profile manifests
- [x] 2.2 `allowBackup`, `fullBackupContent`, `dataExtractionRules` (D5)

## 3. Security sweep

- [x] 3.1 SQL parameters, input/import length and range checks, CSV guard, https-only links
- [x] 3.2 Fix gaps: weight validation in `upsertEntry`, List edit length cap

## 4. Release

- [x] 4.1 Version 0.6.0+12 + version test
- [x] 4.2 Export sub-page goldens
- [x] 4.3 README, release notes, CHANGELOG

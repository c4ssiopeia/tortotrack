## 1. Database
- [x] 1.1 Schema v2 with onCreate + onUpgrade (v1 → v2), seed fixed categories
- [x] 1.2 Category + tally repository methods with validation
- [x] 1.3 Days-within-limit, delete-all incl. energy prefs

## 2. Logic
- [x] 2.1 limits.dart (BMR, use, target, tallies, needsNewLimits, plateau)
- [x] 2.2 energy_prefs.dart, tally_presets.dart

## 3. CSV
- [x] 3.1 tally_csv.dart (quoting + injection neutralisation)
- [x] 3.2 Weight import hardening, Fourmilab privacy

## 4. Tests
- [x] 4.1 Calculation incl. acceptance example, migration, tallies, CSV, Fourmilab

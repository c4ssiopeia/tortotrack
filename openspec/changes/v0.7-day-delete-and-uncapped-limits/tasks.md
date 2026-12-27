## 1. Delete from the day sheet
- [x] 1.1 Database: `deleteDay`, `deleteTalliesForDate` (archived rule, one signal)
- [x] 1.2 Day sheet: "Delete…" button and dialog, no save after a deletion
- [x] 1.3 List: swipe-to-delete removed
- [x] 1.4 Tests: choices, cancel, pending weight edit, archived, tab swipe; goldens

## 2. No caps on deficit and daily use
- [x] 2.1 `limits.dart`: deficit from 0 to the energy use, `isLowTarget`
- [x] 2.2 `LimitsForm`: daily use above 0, message for an adjusted use of 0 or less
- [x] 2.3 Page: low-target note, subtitle "kcal a day", five-digit daily use
- [x] 2.4 Tests for the new bounds and the note; goldens; old caps corrected in specs

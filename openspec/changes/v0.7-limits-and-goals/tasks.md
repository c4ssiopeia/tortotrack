## 1. Data
- [x] 1.1 Schema version 3, v1 and v2 upgrades, same schema as a fresh install
- [x] 1.2 `TallyKind`, snapshot `kind_at_day` by the rules of `limit_at_day`
- [x] 1.3 No cap on active categories, numbers up to 20
- [x] 1.4 Tally CSV column `kind`

## 2. Suggested limits
- [x] 2.1 Target with surplus, own stored value, suggestions capped at 20
- [x] 2.2 Goal choice removed, Settings value read live
- [x] 2.3 Number fields save when typing is done

## 3. Screens
- [x] 3.1 Today row: goal check, bar for many tallies, large text
- [x] 3.2 Category sheet: Limit, Goal, Just count
- [x] 3.3 Day sheet, List and Graph with goals; recommendation from 5 on
- [x] 3.4 Texts: Why page, README, export page

## 4. Checks
- [x] 4.1 Tests, goldens light and dark, README screenshots
- [x] 4.2 Mutation check

## 5. Review fixes
- [x] 5.1 Half-typed numbers never change the stored deficit
- [x] 5.2 A database of a newer version is refused, file unchanged
- [x] 5.3 Touch areas of at least 48 dp on Suggested limits and the category sheet
- [x] 5.4 Tests: archived goals, age field, failed upgrade
- [x] 5.5 Test: applying limits to a just count category keeps every tally
- [x] 5.6 Day sheet: − to 0 and + again on a past day keep the number and kind of that day
- [x] 5.7 "Use these limits" skips archived categories
- [x] 5.8 A typed number is saved when the app goes to the background
- [x] 5.9 The stored weight back then stays exact until it is edited

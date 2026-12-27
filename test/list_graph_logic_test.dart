// Pure logic of the List and Graph tabs (package E, list-graph-update):
// tally text, trend hint selection and days within limit per category.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/graph_screen.dart';
import 'package:tortotrack/pages/table_screen.dart';
import 'package:tortotrack/src/tally_labels.dart';
import 'package:tortotrack/src/tally_presets.dart';

TallyCategory cat(int id, String name,
        {int? limit = 1, String? preset, bool archived = false}) =>
    TallyCategory(
      id: id,
      name: name,
      unit: '',
      dailyLimit: limit,
      sortOrder: id,
      archived: archived,
      presetKey: preset,
    );

TallyEntry tally(String date, int cat, int count, int? limit) =>
    TallyEntry(date: date, categoryId: cat, count: count, limitAtDay: limit);

final oil = cat(1, 'Oil and spreads', limit: 3, preset: TallyPresetKey.oil);
final nuts = cat(2, 'Nuts and nut butter', preset: TallyPresetKey.nuts);
final sweets = cat(3, 'Sweets and snacks', preset: TallyPresetKey.snacks);

/// Trend map with one value per day from [start], [values] in order.
Map<String, double> trendFrom(DateTime start, List<double> values) => {
      for (var i = 0; i < values.length; i++)
        dateToString(DateTime(start.year, start.month, start.day + i)):
            values[i],
    };

void main() {
  group('tallyShortName', () {
    test('built-in categories with default name get the short label', () {
      expect(tallyShortName(oil), 'Oil');
      expect(tallyShortName(nuts), 'Nuts');
      expect(tallyShortName(sweets), 'Sweets');
      expect(
          tallyShortName(cat(4, 'Sugary drinks',
              preset: TallyPresetKey.sugaryDrinks)),
          'Drinks');
      expect(tallyShortName(cat(5, 'Alcohol', preset: TallyPresetKey.alcohol)),
          'Alcohol');
      // Short enough to be shown in full, so it needs no short label.
      expect(
          tallyShortName(
              cat(5, 'Cappuccino', preset: TallyPresetKey.cappuccino)),
          'Cappuccino');
    });

    test('renamed built-in uses the user name, not the preset label', () {
      expect(tallyShortName(cat(1, 'Butter', preset: TallyPresetKey.oil)),
          'Butter');
    });

    test('custom names: full up to 12 chars, else first word', () {
      expect(tallyShortName(cat(6, 'Ice cream')), 'Ice cream');
      expect(tallyShortName(cat(6, 'Twelve chars')), 'Twelve chars');
      expect(tallyShortName(cat(6, 'Chocolate bars')), 'Chocolate');
      expect(tallyShortName(cat(6, '  Crisps  ')), 'Crisps');
    });
  });

  group('tally text', () {
    final cats = [oil, nuts, sweets];

    test('mockup examples', () {
      expect(
          tallySummary(tallyTextParts(
              [tally('d', 1, 2, 3), tally('d', 2, 1, 1)], cats)),
          'Oil 2 · Nuts 1');
      expect(tallySummary(tallyTextParts([tally('d', 3, 2, 1)], cats)),
          'Sweets 2, over');
    });

    test('no entries or only zero counts → "No tallies"', () {
      expect(tallySummary(tallyTextParts(const [], cats)), 'No tallies');
      expect(tallySummary(tallyTextParts([tally('d', 1, 0, 3)], cats)),
          'No tallies');
    });

    test('category order wins over entry order; over flag per part', () {
      final parts = tallyTextParts(
          [tally('d', 3, 2, 1), tally('d', 1, 1, 3)], cats);
      expect(parts.map((p) => p.label), ['Oil 1', 'Sweets 2, over']);
      expect(parts.map((p) => p.overLimit), [false, true]);
    });

    test('at the limit is not over; just-count is never over', () {
      final parts = tallyTextParts(
          [tally('d', 1, 3, 3), tally('d', 2, 5, null)], cats);
      expect(parts.map((p) => p.label), ['Oil 3', 'Nuts 5']);
      expect(parts.any((p) => p.overLimit), isFalse);
    });

    test('a goal is never over, however high the count', () {
      final parts = tallyTextParts([
        const TallyEntry(
            date: 'd', categoryId: 1, count: 9, limitAtDay: 2,
            kindAtDay: TallyKind.goal),
      ], cats);
      expect(parts.single.label, 'Oil 9');
      expect(parts.single.overLimit, isFalse);
    });

    test('limit 0: any tally is over, like every other limit', () {
      final alcohol = cat(5, 'Alcohol', limit: 0, preset: TallyPresetKey.alcohol);
      final parts = tallyTextParts([tally('d', 5, 1, 0)], [...cats, alcohol]);
      expect(parts.single.label, 'Alcohol 1, over');
      expect(parts.single.overLimit, isTrue);
    });

    test('unknown category ids are skipped; archived still named', () {
      final archived = cat(9, 'Old stuff', archived: true);
      expect(
          tallySummary(tallyTextParts(
              [tally('d', 42, 1, 1), tally('d', 9, 1, 1)], [...cats, archived])),
          'Old stuff 1');
    });
  });

  group('selectTrendHint', () {
    final start = DateTime(2026, 11, 1);
    // "Today" = the day after the newest trend value (fresh data).
    DateTime dayAfter(Map<String, double> t) {
      final last = stringToDate((t.keys.toList()..sort()).last);
      return DateTime(last.year, last.month, last.day + 1, 9);
    }

    test('exactly 0.2 kg in 3 weeks is NOT a plateau ("unter 0,2 kg")', () {
      final t = trendFrom(start, [
        for (var i = 0; i < 22; i++) i == 21 ? 79.8 : 80.0,
      ]);
      expect(selectTrendHint(t, WeightGoal.lose, today: dayAfter(t)),
          TrendHintKind.towardGoal);
    });

    test('newest weight older than 7 days → stale, relative to today', () {
      final t = trendFrom(start, [for (var i = 0; i < 10; i++) 85 - 0.1 * i]);
      final last = DateTime(2026, 11, 10);
      expect(selectTrendHint(t, WeightGoal.lose, today: last.add(const Duration(days: 7))),
          TrendHintKind.towardGoal); // exactly 7 days: still fresh
      expect(selectTrendHint(t, WeightGoal.lose, today: last.add(const Duration(days: 8))),
          TrendHintKind.stale);
      // Stale beats not-enough-data, too.
      expect(
          selectTrendHint(trendFrom(start, [80, 80]), WeightGoal.lose,
              today: DateTime(2026, 12, 1)),
          TrendHintKind.stale);
      final h = trendHintText(TrendHintKind.stale, WeightGoal.lose);
      expect(h.body, contains('Weigh in again'));
    });

    test('less than 8 days → not enough data', () {
      expect(selectTrendHint(trendFrom(start, List.filled(7, 80.0)),
          WeightGoal.lose, today: start.add(const Duration(days: 7))), TrendHintKind.notEnoughData);
      expect(selectTrendHint(const {}, WeightGoal.lose, today: start),
          TrendHintKind.notEnoughData);
    });

    test('falling trend while losing → toward goal', () {
      final t = trendFrom(start, [for (var i = 0; i < 10; i++) 85 - 0.1 * i]);
      expect(selectTrendHint(t, WeightGoal.lose, today: dayAfter(t)), TrendHintKind.towardGoal);
      expect(selectTrendHint(t, WeightGoal.gain, today: dayAfter(t)), TrendHintKind.awayFromGoal);
      expect(selectTrendHint(t, WeightGoal.maintain, today: dayAfter(t)), TrendHintKind.steady);
    });

    test('rising trend while losing → away from goal', () {
      final t = trendFrom(start, [for (var i = 0; i < 10; i++) 80 + 0.1 * i]);
      expect(selectTrendHint(t, WeightGoal.lose, today: dayAfter(t)), TrendHintKind.awayFromGoal);
    });

    test('3 weeks with less than 0.2 kg change → plateau', () {
      // 22 days, total change 0.15 kg, but the last week still falls a bit.
      final t = trendFrom(start, [
        for (var i = 0; i < 22; i++) i < 15 ? 80.0 : 80.0 - 0.02 * (i - 14),
      ]);
      expect(selectTrendHint(t, WeightGoal.lose, today: dayAfter(t)), TrendHintKind.plateau);
      expect(selectTrendHint(t, WeightGoal.gain, today: dayAfter(t)), TrendHintKind.plateau);
      // Maintaining: a plateau is the goal, not a problem.
      expect(selectTrendHint(t, WeightGoal.maintain, today: dayAfter(t)), TrendHintKind.steady);
    });

    test('0.2 kg or more in 3 weeks is not a plateau', () {
      final t = trendFrom(start, [
        for (var i = 0; i < 22; i++) 80.0 - 0.01 * i, // 0.21 kg in 21 days
      ]);
      expect(selectTrendHint(t, WeightGoal.lose, today: dayAfter(t)), TrendHintKind.towardGoal);
    });

    test('flat week without 3 weeks of history → steady', () {
      expect(selectTrendHint(trendFrom(start, List.filled(10, 80.0)),
          WeightGoal.lose, today: start.add(const Duration(days: 10))), TrendHintKind.steady);
    });
  });

  group('trendHintText', () {
    test('mockup wording for a falling trend', () {
      final h = trendHintText(TrendHintKind.towardGoal, WeightGoal.lose);
      expect(h.lead, 'Your trend is still falling.');
      expect(h.body, 'Nothing to change right now.');
      expect(h.link, isNull);
    });

    test('plateau suggests 100 kcal and links to Suggested limits', () {
      final h = trendHintText(TrendHintKind.plateau, WeightGoal.lose);
      expect(h.body, contains('0.2 kg'));
      expect(h.body, contains('100 kcal less'));
      expect(h.link, 'Suggested limits');
      expect(trendHintText(TrendHintKind.plateau, WeightGoal.gain).body,
          contains('100 kcal more'));
      expect(
          trendHintText(TrendHintKind.plateau, WeightGoal.lose, useLbs: true)
              .body,
          contains('0.4 lbs'));
    });

    test('every kind has text', () {
      for (final k in TrendHintKind.values) {
        for (final g in WeightGoal.values) {
          final h = trendHintText(k, g);
          expect(h.lead, isNotEmpty);
          expect(h.body, isNotEmpty);
        }
      }
    });
  });

  group('isDayLogged', () {
    test('weight or a tally > 0 logs a day; zero rows do not', () {
      expect(isDayLogged(const [], hasWeight: true), isTrue);
      expect(isDayLogged(const [], hasWeight: false), isFalse);
      expect(isDayLogged([tally('d', 1, 0, 3)], hasWeight: false), isFalse);
      expect(isDayLogged([tally('d', 1, 1, 3)], hasWeight: false), isTrue);
    });

    test('isDayWithinLimit builds on it', () {
      expect(isDayWithinLimit([tally('d', 1, 0, 3)]), isFalse);
      expect(isDayWithinLimit(const [], hasWeight: true), isTrue);
      expect(isDayWithinLimit([tally('d', 1, 4, 3)], hasWeight: true), isFalse);
    });
  });

  group('validateWeightInput', () {
    test('accepts 20–500 kg with dot or comma', () {
      expect(validateWeightInput('20', false), isNull);
      expect(validateWeightInput('81,4', false), isNull);
      expect(validateWeightInput(' 500.0 ', false), isNull);
    });

    test('rejects empty, garbage, 0, negative, too small, too big', () {
      expect(validateWeightInput('', false), 'Please enter a weight.');
      expect(validateWeightInput(null, false), 'Please enter a weight.');
      expect(validateWeightInput('abc', false), contains('Enter a number'));
      expect(validateWeightInput('NaN', false), contains('Enter a number'));
      for (final v in ['0', '-80', '19.9', '500.1', '8150', '1e9']) {
        expect(validateWeightInput(v, false),
            'Enter a weight between 20 and 500 kg.', reason: v);
      }
    });

    test('lbs are converted before the range check', () {
      expect(validateWeightInput('180', true), isNull); // ≈ 81.6 kg
      expect(validateWeightInput('40', true),
          'Enter a weight between 44 and 1102 lbs.'); // ≈ 18.1 kg
      expect(validateWeightInput('1103', true), isNotNull);
    });
  });

  group('categoryWeeks', () {
    final today = DateTime(2026, 12, 25, 18);
    // Window: Dec 19 … Dec 25.

    test('window is 7 days, oldest first, ending today', () {
      final w = categoryWeeks(
        activeCategories: [oil],
        tallies: [tally('2026-12-19', 1, 4, 3)],
        weightDates: {'2026-12-18', '2026-12-25'},
        today: today,
      );
      expect(w.single.days, [
        DayLimitState.over, // Dec 19: 4 > 3
        for (var i = 0; i < 5; i++) DayLimitState.notLogged,
        DayLimitState.within, // Dec 25: weight only → 0 oil → within
      ]);
      expect(w.single.withinCount, 1);
    });

    test('a tally of another category marks the day logged', () {
      final w = categoryWeeks(
        activeCategories: [oil, nuts],
        tallies: [tally('2026-12-24', 2, 2, 1)],
        weightDates: const {},
        today: today,
      );
      expect(w[0].days[5], DayLimitState.within); // oil: no row = 0
      expect(w[1].days[5], DayLimitState.over); // nuts 2 > 1
      expect(w[0].withinCount, 1);
      expect(w[1].withinCount, 0);
    });

    test('zero-count rows do not make a day logged', () {
      final w = categoryWeeks(
        activeCategories: [oil],
        tallies: [tally('2026-12-24', 1, 0, 3)],
        weightDates: const {},
        today: today,
      );
      expect(w.single.days.every((d) => d == DayLimitState.notLogged), isTrue);
    });

    test('limit snapshot of the day decides, not today\'s limit', () {
      // Today's limit is 3, but on Dec 23 it was 1 → 2 tallies were over.
      final w = categoryWeeks(
        activeCategories: [oil],
        tallies: [tally('2026-12-23', 1, 2, 1)],
        weightDates: const {},
        today: today,
      );
      expect(w.single.days[4], DayLimitState.over);
    });

    test('just-count and archived categories are left out', () {
      final w = categoryWeeks(
        activeCategories: [
          oil,
          cat(7, 'Coffee', limit: null),
          cat(8, 'Old', archived: true),
        ],
        tallies: const [],
        weightDates: const {},
        today: today,
      );
      expect(w.map((e) => e.category.name), ['Oil and spreads']);
    });

    test('limit 0: within only with 0 tallies', () {
      final alcohol = cat(5, 'Alcohol', limit: 0, preset: TallyPresetKey.alcohol);
      final w = categoryWeeks(
        activeCategories: [alcohol],
        tallies: [tally('2026-12-24', 5, 1, 0), tally('2026-12-23', 5, 0, 0)],
        weightDates: {'2026-12-23', '2026-12-25'},
        today: today,
      );
      expect(w.single.days[4], DayLimitState.within); // Dec 23: 0 tallies
      expect(w.single.days[5], DayLimitState.over); // Dec 24: 1 > 0
      expect(w.single.days[6], DayLimitState.within); // Dec 25: no row = 0
      expect(w.single.withinCount, 2);
    });

    test('goal: reached days count, others are "missed", never "over"', () {
      const goal = TallyCategory(
          id: 1, name: 'Oil', unit: '', dailyLimit: 2, sortOrder: 0,
          archived: false, kind: TallyKind.goal);
      TallyEntry entry(String d, int n) => TallyEntry(
          date: d, categoryId: 1, count: n, limitAtDay: 2,
          kindAtDay: TallyKind.goal);
      final w = categoryWeeks(
        activeCategories: [goal],
        tallies: [
          tally('2026-12-19', 1, 4, 3), // was a limit that day, and over
          tally('2026-12-20', 1, 1, 3), // was a limit that day, and kept
          entry('2026-12-21', 1),
          entry('2026-12-22', 2),
          entry('2026-12-23', 5),
        ],
        weightDates: {'2026-12-24'}, // logged, 0 tallies
        today: today,
      );
      expect(w.single.days, [
        DayLimitState.over,
        DayLimitState.within,
        DayLimitState.missed,
        DayLimitState.within,
        DayLimitState.within,
        DayLimitState.missed,
        DayLimitState.notLogged,
      ]);
      expect(w.single.withinCount, 3);
    });

    testWidgets('limit: 0 tallies look exactly as good as a used-up limit',
        (tester) async {
      final w = categoryWeeks(
        activeCategories: [oil],
        tallies: [
          tally('2026-12-23', 1, 2, 3),
          tally('2026-12-24', 1, 3, 3),
        ],
        weightDates: {'2026-12-22'}, // logged, 0 tallies
        today: today,
      );
      expect(w.single.days.sublist(3, 6), everyElement(DayLimitState.within));
      expect(w.single.withinCount, 3);

      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: DaysWithinLimitCard(weeks: w))));
      final marks = tester
          .widgetList<Container>(find.descendant(
              of: find.byType(Row), matching: find.byType(Container)))
          .map((m) => m.decoration)
          .toList();
      expect(marks, hasLength(7));
      expect(marks.sublist(3, 6).toSet(), hasLength(1));
      expect(marks[3], isNot(marks[2])); // Dec 21: nothing logged
      expect(find.text('3 of 7'), findsOneWidget);
    });

    testWidgets('a missed goal looks like an exceeded limit, unlogged does not',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: DaysWithinLimitCard(weeks: [
        CategoryWeek(oil, const [
          DayLimitState.over,
          DayLimitState.missed,
          DayLimitState.notLogged,
        ]),
      ]))));
      final marks = tester
          .widgetList<Container>(find.descendant(
              of: find.byType(Row), matching: find.byType(Container)))
          .map((m) => m.decoration)
          .toList();
      expect(marks[1], marks[0]);
      expect(marks[2], isNot(marks[0]));
    });

    test('all seven days within → 7 of 7', () {
      final w = categoryWeeks(
        activeCategories: [sweets],
        tallies: const [],
        weightDates: {
          for (var d = 19; d <= 25; d++) '2026-12-$d',
        },
        today: today,
      );
      expect(w.single.withinCount, 7);
    });
  });
}

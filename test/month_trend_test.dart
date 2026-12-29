// Month change shown above the chart ("This month: …").
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/src/month_trend.dart';
import 'package:tortotrack/src/theme.dart';

import 'golden_fonts.dart';
import 'today_test_utils.dart';

void main() {
  final dec = DateTime(2026, 12);

  test('null without two trend days in the month', () {
    expect(monthTrend(const {}, dec), isNull);
    expect(monthTrend({'2026-12-05': 80}, dec), isNull);
    // The second value is in another month (or another year's December).
    expect(monthTrend({'2026-11-30': 81, '2026-12-01': 80}, dec), isNull);
    expect(monthTrend({'2025-12-30': 81, '2026-12-01': 80}, dec), isNull);
  });

  test('from the first to the last day of the month, in any map order', () {
    final t = monthTrend({
      for (var d = 31; d >= 1; d--)
        '2026-12-${'$d'.padLeft(2, '0')}': 80 - (d - 1) / 30,
      '2027-01-01': 60.0,
      '2026-11-30': 99.0,
    }, DateTime(2026, 12, 24, 18))!;
    expect(t.changeKg, closeTo(-1, 1e-9));
    expect(t.days, 30);
  });

  test('a rising trend is positive', () {
    final t = monthTrend({'2026-12-01': 80, '2026-12-02': 80.3}, dec)!;
    expect(t.changeKg, closeTo(0.3, 1e-9));
    expect(t.days, 1);
  });

  test('calendar days, also across a daylight saving change', () {
    for (final m in [3, 10, 11]) {
      final t = monthTrend({
        for (var d = 1; d <= 30; d++)
          dateToString(DateTime(2026, m, d)): 80 - d * 0.01,
      }, DateTime(2026, m))!;
      expect(t.days, 29, reason: '$m');
    }
  });

  test('a restart after a long break is not compared with the time before', () {
    // Old, lower weights, more than 7 days without one, then a new start.
    // The newest day is lower than the first, so the month must say "down".
    final trend = calculateTrend({
      '2026-11-08': 78.0,
      '2026-11-09': 78.2,
      '2026-11-10': 78.1,
      '2026-12-01': 82.0,
      '2026-12-02': 80.5,
    });
    final t = monthTrend(trend, dec)!;
    expect(t.changeKg, closeTo(-0.15, 1e-9));
    expect(t.days, 1);
  });

  test('a restart within the month: only the days since then count', () {
    final trend = calculateTrend({
      '2026-12-01': 78.0,
      '2026-12-02': 78.0,
      '2026-12-11': 82.0, // 9 days later
      '2026-12-12': 80.5,
    });
    final t = monthTrend(trend, dec)!;
    expect(t.changeKg, closeTo(-0.15, 1e-9));
    expect(t.days, 1);
    // Only one day since the restart: nothing to compare.
    expect(monthTrend({...trend}..remove('2026-12-12'), dec), isNull);
    // A break of exactly 7 days is bridged.
    final bridged =
        calculateTrend({'2026-12-01': 78.0, '2026-12-08': 82.0});
    expect(monthTrend(bridged, dec)!.days, 7);
  });

  group('monthChangeText', () {
    setUp(resetPrefs);
    tearDown(resetPrefs);

    /// [days] trend days from [first] on, changing by [step] kg a day.
    Map<String, double> steps(DateTime first, int days, double step) => {
          for (var i = 0; i < days; i++)
            dateToString(DateTime(first.year, first.month, first.day + i)):
                80 + i * step,
        };
    String? text(Map<String, double> trend, DateTime today,
            {DateTime? month, bool lbs = false}) =>
        switch (monthChangeText(trend,
            month: month ?? DateTime(today.year, today.month),
            today: today,
            useLbs: lbs)) {
          final line? => visibleText(line),
          null => null,
        };

    testWidgets('large font: the bracket never breaks', (tester) async {
      await loadAppFonts();
      for (final (days, first) in [
        (11, DateTime(2026, 12, 1)),
        (5, DateTime(2026, 11, 28)), // "in 4 days"
      ]) {
        final last = DateTime(first.year, first.month, first.day + days - 1);
        for (final lbs in [false, true]) {
          final line = monthChangeText(steps(first, days, -0.1),
              month: last, today: last, useLbs: lbs)!;
          for (final width in [320.0, 360.0, 390.0, 420.0]) {
            for (final scale in [1.0, 1.3, 1.6, 2.0]) {
              final painter = TextPainter(
                text: TextSpan(
                    text: line,
                    style: const TextStyle(
                        fontFamily: TortoFonts.body, fontSize: 14)),
                textDirection: TextDirection.ltr,
                textScaler: TextScaler.linear(scale),
              )..layout(maxWidth: width);
              final boxes = painter.getBoxesForSelection(TextSelection(
                  baseOffset: line.indexOf('('), extentOffset: line.length));
              expect({for (final b in boxes) b.top.round()}, hasLength(1),
                  reason: '$line, $width dp, x$scale');
              painter.dispose();
            }
          }
        }
      }
    });

    test('current month: total and the weekly text', () {
      final t = steps(DateTime(2026, 12, 1), 11, -0.1);
      expect(text(t, DateTime(2026, 12, 11, 18)),
          'This month: \u22121.00 kg  (\u22120.70 kg/week)');
      expect(text(t, DateTime(2026, 12, 11), lbs: true),
          'This month: \u22122.20 lbs  (\u22121.54 lbs/week)');
    });

    test('a trend of a few days within the month is said only once', () {
      for (final (days, total) in [(2, '0.10'), (5, '0.40'), (7, '0.60')]) {
        final first = DateTime(2026, 12, 10);
        expect(
            text(steps(first, days, -0.1), DateTime(2026, 12, 9 + days)),
            'This month: \u2212$total kg',
            reason: '$days');
      }
      // A full week: the bracket says something new, "per week".
      expect(text(steps(DateTime(2026, 12, 10), 8, -0.1), DateTime(2026, 12, 17)),
          'This month: \u22120.70 kg  (\u22120.70 kg/week)');
    });

    test('a trend from last month: other span, so both are shown', () {
      final t = steps(DateTime(2026, 11, 29), 5, -0.1); // to Dec 3
      expect(text(t, DateTime(2026, 12, 3)),
          'This month: \u22120.20 kg  (\u22120.40 kg in 4 days)');
    });

    test('1st of the month: the weekly text alone', () {
      final t = steps(DateTime(2026, 11, 20), 12, -0.1); // to Dec 1
      expect(text(t, DateTime(2026, 12, 1)), '\u22120.70 kg/week');
      // Not weighed yet in the new month.
      expect(text({...t}..remove('2026-12-01'), DateTime(2026, 12, 1)),
          '\u22120.70 kg/week');
    });

    test('first day: no line; outdated: no bracket', () {
      expect(text(const {}, DateTime(2026, 12, 1)), isNull);
      expect(text({'2026-12-05': 80}, DateTime(2026, 12, 5)), isNull);
      final t = steps(DateTime(2026, 12, 1), 11, -0.1); // to Dec 11
      expect(text(t, DateTime(2026, 12, 19)), 'This month: \u22121.00 kg');
    });

    test('an earlier month keeps its average per week', () {
      final t = steps(DateTime(2026, 11, 1), 40, -0.02);
      expect(text(t, DateTime(2026, 12, 10), month: DateTime(2026, 11)),
          'This month: \u22120.58 kg  (\u22120.14 kg/week)');
      expect(text(t, DateTime(2027, 11, 10), month: DateTime(2026, 11)),
          'This month: \u22120.58 kg  (\u22120.14 kg/week)');
    });

    test('plus sign, and no sign for a change that rounds to 0.00', () {
      final up = steps(DateTime(2026, 12, 1), 11, 0.1);
      expect(text(up, DateTime(2026, 12, 11)),
          'This month: +1.00 kg  (+0.70 kg/week)');
      for (final step in [0.0, 0.0001, -0.0001]) {
        expect(
            text(steps(DateTime(2026, 12, 1), 11, step), DateTime(2026, 12, 11)),
            'This month: 0.00 kg  (0.00 kg/week)');
      }
    });
  });
}

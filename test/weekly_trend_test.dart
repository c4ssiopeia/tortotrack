// Change of the trend weight (lib/src/weekly_trend.dart). Invented numbers.
import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/src/weekly_trend.dart';

import 'today_test_utils.dart';

/// Consecutive calendar days starting at [first], one per value.
Map<String, double> run(DateTime first, List<double> values) => {
      for (var i = 0; i < values.length; i++)
        dateToString(DateTime(first.year, first.month, first.day + i)):
            values[i],
    };

void main() {
  setUp(resetPrefs);
  tearDown(resetPrefs);

  /// Trend map from [first] on that changes by [step] kg per day.
  Map<String, double> steps(DateTime first, int days, {double step = -0.1}) =>
      run(first, [for (var i = 0; i < days; i++) 80 + i * step]);

  void expectChange(WeeklyTrend t, double change, int days,
      TrendDirection direction, String text) {
    expect(t.changeKg, closeTo(change, 1e-9));
    expect(t.days, days);
    expect(t.direction, direction);
    expect(formatWeeklyTrend(t, useLbs: false), text);
  }

  test('a restart after months is never compared with the old trend', () {
    final trend = calculateTrend({
      ...run(DateTime(2026, 3, 1), List.filled(10, 80.0)),
      '2026-12-25': 82.0,
      '2026-12-26': 80.5,
    });
    final t = weeklyTrend(trend, '2026-12-26');
    expect(t.latestKg, closeTo(81.85, 1e-9));
    expectChange(t, -0.15, 1, TrendDirection.falling, '−0.15 kg in 1 day');
  });

  test('no trend, first day, first day after a restart', () {
    final none = weeklyTrend(const {}, '2026-12-26');
    expect(none.latestKg, isNull);
    for (final trend in [
      {'2026-12-26': 82.0},
      {'2026-12-10': 84.0, '2026-12-26': 82.0},
    ]) {
      final t = weeklyTrend(trend, '2026-12-26');
      expect(t.latestKg, 82.0);
      expect(t.changeKg, isNull);
      expect(t.days, isNull);
      expect(t.direction, isNull);
      expect(formatWeeklyTrend(t, useLbs: false), isNull);
    }
  });

  test('caption: "Starting weight" only without an earlier day in the run', () {
    void expectCaption(Map<String, double> weights, String today,
        {required bool first}) {
      final t = weeklyTrend(calculateTrend(weights), today);
      expect(t.isFirstDay, first, reason: '$weights on $today');
      expect(t.caption, first ? 'Starting weight' : 'Trend weight');
    }

    // The very first weight, today and some days ago.
    expectCaption({'2026-12-26': 82}, '2026-12-26', first: true);
    expectCaption({'2026-12-23': 82}, '2026-12-26', first: true);
    // Second trend day, also when the days between were not weighed.
    expectCaption({'2026-12-25': 82, '2026-12-26': 81}, '2026-12-26',
        first: false);
    expectCaption({'2026-12-19': 82, '2026-12-26': 81}, '2026-12-26',
        first: false);
    // Restart after more than 7 days, and the day after it.
    expectCaption({'2026-12-18': 82, '2026-12-26': 81}, '2026-12-26',
        first: true);
    expectCaption({'2026-12-17': 82, '2026-12-25': 81, '2026-12-26': 81},
        '2026-12-26',
        first: false);
    // Newest weight more than 7 days old: only its own run counts.
    expectCaption({'2026-12-01': 82, '2026-12-02': 81}, '2026-12-26',
        first: false);
    expectCaption({'2026-12-02': 82}, '2026-12-26', first: true);
    expectCaption({'2026-11-01': 83, '2026-11-02': 83, '2026-12-02': 82},
        '2026-12-26',
        first: true);
    // Later days do not count, and without any weight there is no first day.
    final future = weeklyTrend(
        {'2026-12-26': 82.0, '2026-12-27': 81.9}, '2026-12-26');
    expect(future.isFirstDay, isTrue);
    expectCaption({}, '2026-12-26', first: false);
  });

  test('run reaching 6, 7 and 8 days back', () {
    final first = DateTime(2026, 12, 1);
    expectChange(weeklyTrend(steps(first, 7), '2026-12-07'), -0.6, 6,
        TrendDirection.falling, '−0.60 kg in 6 days');
    expectChange(weeklyTrend(steps(first, 8), '2026-12-08'), -0.7, 7,
        TrendDirection.falling, '−0.70 kg/week');
    // A longer run still compares with exactly 7 days earlier.
    expectChange(weeklyTrend(steps(first, 9), '2026-12-09'), -0.7, 7,
        TrendDirection.falling, '−0.70 kg/week');
  });

  test('gap of 7 days is one trend, gap of 8 days a restart', () {
    final week = calculateTrend({'2026-12-01': 82.0, '2026-12-08': 80.0});
    final t = weeklyTrend(week, '2026-12-08');
    expect(t.days, 7);
    expect(t.changeKg, closeTo(week['2026-12-08']! - 82.0, 1e-9));
    final longer = calculateTrend({'2026-12-01': 82.0, '2026-12-09': 80.0});
    expect(weeklyTrend(longer, '2026-12-09').changeKg, isNull);
  });

  test('stale from 8 days after the newest day on', () {
    final trend = steps(DateTime(2026, 12, 1), 9); // newest: Dec 9
    expect(weeklyTrend(trend, '2026-12-16').changeKg, isNotNull);
    final t = weeklyTrend(trend, '2026-12-17');
    expect(t.latestKg, closeTo(79.2, 1e-9));
    expect(t.changeKg, isNull);
    expect(t.direction, isNull);
    expect(formatWeeklyTrend(t, useLbs: false), isNull);
  });

  test('clock changes, month and year change, leap day', () {
    for (final (first, today) in [
      (DateTime(2026, 3, 25), '2026-04-01'), // EU clocks forward Mar 29
      (DateTime(2026, 3, 5), '2026-03-12'), // US clocks forward Mar 8
      (DateTime(2026, 10, 22), '2026-10-29'), // EU clocks back Oct 25
      (DateTime(2026, 10, 28), '2026-11-04'), // US clocks back Nov 1
      (DateTime(2026, 12, 28), '2027-01-04'),
      (DateTime(2028, 2, 26), '2028-03-04'),
    ]) {
      expectChange(weeklyTrend(steps(first, 8), today), -0.7, 7,
          TrendDirection.falling, '−0.70 kg/week');
      expectChange(weeklyTrend(steps(first, 8)..remove(dateToString(first)),
          today), -0.6, 6, TrendDirection.falling, '−0.60 kg in 6 days');
    }
    // Staleness counts calendar days across the clock change, too.
    final trend = {'2026-10-19': 80.1, '2026-10-20': 80.0};
    expect(weeklyTrend(trend, '2026-10-27').changeKg, isNotNull);
    expect(weeklyTrend(trend, '2026-10-28').changeKg, isNull);
  });

  test('days after today are ignored, map order does not matter', () {
    final trend = {
      '2026-12-30': 70.0,
      '2026-12-26': 80.0,
      '2026-12-27': 75.0,
      '2026-12-25': 80.3,
    };
    expectChange(weeklyTrend(trend, '2026-12-26'), -0.3, 1,
        TrendDirection.falling, '−0.30 kg in 1 day');
    expect(weeklyTrend({'2026-12-27': 80.0}, '2026-12-26').latestKg, isNull);
  });

  test('flat below 0.10 kg, in kg also for lbs', () {
    WeeklyTrend of(double change) => weeklyTrend(
        {'2026-12-25': 80.0, '2026-12-26': 80.0 + change}, '2026-12-26');
    expect(of(0).direction, TrendDirection.flat);
    expect(of(0.09).direction, TrendDirection.flat);
    expect(of(-0.09).direction, TrendDirection.flat);
    expect(of(0.1).direction, TrendDirection.rising);
    expect(of(-0.1).direction, TrendDirection.falling);
    // Judged as shown: 0.097 reads "0.10", 0.094 reads "0.09".
    expect(of(-0.097).direction, TrendDirection.falling);
    expect(of(0.094).direction, TrendDirection.flat);
    // 0.09 kg are 0.20 lbs: still flat.
    expect(formatWeeklyTrend(of(-0.09), useLbs: true), '−0.20 lbs in 1 day');
  });

  test('text: sign, unit, separator, spoken form', () {
    WeeklyTrend week(double change) => weeklyTrend(
        run(DateTime(2026, 12, 19), [80, 80, 80, 80, 80, 80, 80, 80 + change]),
        '2026-12-26');
    expect(formatWeeklyTrend(week(0.45), useLbs: false), '+0.45 kg/week');
    expect(formatWeeklyTrend(week(-0.7), useLbs: true), '−1.54 lbs/week');
    expect(formatWeeklyTrend(week(-0.7), useLbs: false)!.codeUnitAt(0), 0x2212);
    expect(formatWeeklyTrend(week(-0.7), useLbs: false, spoken: true),
        '−0.70 kg per week');
    for (final tiny in [0.0, 0.004, -0.004]) {
      expect(formatWeeklyTrend(week(tiny), useLbs: false), '0.00 kg/week');
    }
    expect(formatWeeklyTrend(week(-0.004), useLbs: true), '−0.01 lbs/week');
    expect(
        formatWeeklyTrend(
            weeklyTrend(steps(DateTime(2026, 12, 22), 5, step: -0.08),
                '2026-12-26'),
            useLbs: false),
        '−0.32 kg in 4 days');
    decimalSeparatorNotifier.value = DecimalSeparator.comma;
    expect(formatWeeklyTrend(week(-0.7), useLbs: false), '−0,70 kg/week');
    expect(formatWeeklyTrend(week(-0.001), useLbs: false), '0,00 kg/week');
  });
}

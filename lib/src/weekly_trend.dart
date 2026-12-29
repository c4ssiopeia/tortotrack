// How fast the trend weight changes, in one place for every tab.
//
// The trend (moving average, see calculateTrend) starts afresh after a
// weighing break of more than 7 days. The days of such a break are missing
// from the trend map, while shorter breaks are filled in. So "an unbroken run
// of calendar days" in the map means "one trend without a restart", and the
// change is only ever measured inside the newest run: comparing across a
// restart would report a jump that nobody measured.
import 'number_format.dart';

/// Below this change (kg) the trend counts as flat. Always compared in kg, so
/// the arrow is the same for kg and lbs users.
const double flatTrendKg = 0.10;

/// Days between the two values of a full comparison ("per week").
const int trendWeekDays = 7;

enum TrendDirection { falling, flat, rising }

/// Newest trend weight and its change, see [weeklyTrend].
class WeeklyTrend {
  const WeeklyTrend._(
      {this.latestKg, this.changeKg, this.days, this.isFirstDay = false});

  /// Trend weight on the newest day; `null` if there is no
  /// weight yet.
  final double? latestKg;

  /// Newest minus older trend weight. `null` on the first day of a trend
  /// (nothing to compare with yet) and when the newest trend day is more than
  /// [trendWeekDays] days before today: a change from back then says nothing
  /// about now.
  final double? changeKg;

  /// Days between those two values: 7 = a full week, 1 to 6 = a younger
  /// trend. Set together with [changeKg].
  final int? days;

  /// Whether the newest trend day has no earlier day in its run: the very first
  /// weight, or the first one after a restart. The trend weight is then simply
  /// the weight itself. Does not depend on how long ago that day is.
  final bool isFirstDay;

  /// What [latestKg] is called on screen and by screen readers.
  String get caption => isFirstDay ? 'Starting weight' : 'Trend weight';

  /// Direction of [changeKg], `null` while no change is known.
  TrendDirection? get direction {
    final change = changeKg;
    if (change == null) return null;
    // Judged by the two decimals the user sees, so that the arrow never
    // contradicts the number: 0.097 kg reads "0.10" and is not flat.
    if (double.parse(change.abs().toStringAsFixed(2)) < flatTrendKg) {
      return TrendDirection.flat;
    }
    return change < 0 ? TrendDirection.falling : TrendDirection.rising;
  }
}

/// Computes the change of the trend at the newest day up to [today].
///
/// [trend] maps `YYYY-MM-DD` to kg, as returned by calculateTrend; [today] is
/// the logical day in the same form (logicalTodayString). Days after [today]
/// are ignored. Callers should leave entries after [today] out before
/// calculating the trend, otherwise such an entry also shapes the filled-in
/// days before it.
WeeklyTrend weeklyTrend(Map<String, double> trend, String today) {
  String? newest;
  for (final day in trend.keys) {
    if (day.compareTo(today) > 0) continue;
    if (newest == null || day.compareTo(newest) > 0) newest = day;
  }
  if (newest == null) return const WeeklyTrend._();

  final latest = trend[newest]!;
  final newestDay = _utcDay(newest);
  final change = trendChangeUpTo(trend, newest, maxDays: trendWeekDays);
  if (change == null) {
    return WeeklyTrend._(latestKg: latest, isFirstDay: true);
  }
  if (_utcDay(today).difference(newestDay).inDays > trendWeekDays) {
    return WeeklyTrend._(latestKg: latest);
  }
  return WeeklyTrend._(
      latestKg: latest, changeKg: change.changeKg, days: change.days);
}

/// Change of the trend up to [day] (a key of [trend]) and the number of days
/// it covers: at most [maxDays], fewer if the trend started or restarted later.
/// `null` if there is no earlier day to compare with.
({double changeKg, int days})? trendChangeUpTo(
    Map<String, double> trend, String day,
    {required int maxDays}) {
  final lastDay = _utcDay(day);
  final last = trend[day]!;
  // Walk back day by day until the span is full or a day is missing (restart).
  var days = 0;
  var first = last;
  while (days < maxDays) {
    final earlier = trend[_dayBefore(lastDay, days + 1)];
    if (earlier == null) break;
    first = earlier;
    days++;
  }
  return days == 0 ? null : (changeKg: last - first, days: days);
}

/// The change as text: "−0.70 kg/week", "−0.15 kg in 1 day", "+0.32 lbs in 4
/// days"; `null` while no change is known. A change that rounds to 0.00 has
/// no sign. [spoken] gives the form for screen readers ("−0.70 kg per week").
String? formatWeeklyTrend(WeeklyTrend trend,
    {required bool useLbs, bool spoken = false}) {
  final change = trend.changeKg;
  final days = trend.days;
  if (change == null || days == null) return null;
  final period = days == trendWeekDays
      ? (spoken ? ' per week' : '/week')
      : (days == 1 ? ' in 1 day' : ' in $days days');
  return '${formatWeightChange(change, useLbs)}$period';
}

// Calendar days as UTC midnights: UTC has no clock changes, so days are
// always exactly 24 h apart.
DateTime _utcDay(String day) => DateTime.parse('${day}T00:00:00Z');

String _dayBefore(DateTime day, int n) =>
    day.subtract(Duration(days: n)).toIso8601String().substring(0, 10);

// Change of the trend within a month, and the line above the chart about it.
import 'package:intl/intl.dart';

import '../database/weight_entry.dart';
import 'number_format.dart';
import 'weekly_trend.dart';

/// Change of the trend within one month: [changeKg] over the last [days]
/// calendar days up to the month's last trend day (at least 1).
typedef MonthTrend = ({double changeKg, int days});

/// Works out the [MonthTrend] of [month] (only its year and month count) from
/// a trend map ('YYYY-MM-DD' → kg, as produced by `calculateTrend`).
///
/// Counts from the first trend day of the month or, if the trend started anew
/// within the month (weighing break of more than 7 days), from that restart:
/// values from before a restart or from another month are never compared with.
/// `null` if that leaves no two days.
MonthTrend? monthTrend(Map<String, double> trendByDate, DateTime month) {
  final prefix = DateFormat('yyyy-MM').format(month);
  String? last;
  for (final day in trendByDate.keys) {
    if (!day.startsWith(prefix)) continue;
    if (last == null || day.compareTo(last) > 0) last = day;
  }
  if (last == null) return null;
  return trendChangeUpTo(trendByDate, last,
      maxDays: stringToDate(last).day - 1);
}

/// The line above the chart of [month], or `null` if nothing is known.
///
/// - current month: "This month: −1.55 kg  (−0.70 kg/week)". The bracket is
///   the text the turtle on Today shows. It is left out while no change is
///   known and when it would only repeat the month (a trend of a few days).
///   Early in the month, before there is a month change, it stands alone.
/// - earlier months: the bracket is that month's average per week.
///
/// [trend] must not contain days shaped by entries after [today].
String? monthChangeText(Map<String, double> trend,
    {required DateTime month, required DateTime today, required bool useLbs}) {
  final total = monthTrend(trend, month);
  final totalText = total == null
      ? null
      : 'This month: ${formatWeightChange(total.changeKg, useLbs)}';

  if (month.year != today.year || month.month != today.month) {
    if (total == null) return null;
    final perWeek = total.changeKg / total.days * trendWeekDays;
    return '$totalText  ${_bracket('${formatWeightChange(perWeek, useLbs)}/week')}';
  }

  final weekly = weeklyTrend(trend, dateToString(today));
  final weeklyText = formatWeeklyTrend(weekly, useLbs: useLbs);
  if (totalText == null || weeklyText == null) return totalText ?? weeklyText;
  // Both end on the newest trend day, so equal length means the same change.
  final repeats = weekly.days! < trendWeekDays && weekly.days == total!.days;
  return repeats ? totalText : '$totalText  ${_bracket(weeklyText)}';
}

/// [text] in brackets that stay on one line with a large font: with no-break
/// spaces, and a word joiner (invisible) where "/" would allow a break.
String _bracket(String text) =>
    '(${text.replaceAll(' ', '\u00A0').replaceAll('/', '/\u2060')})';

// The app's "logical day" (owner decision E23, v0.6.1).
//
// A tortotrack day starts at [dayStartHour] local time, not at midnight:
// a snack at 00:30 belongs to the evening before, which is how people think
// about their day. EVERY place that needs "today" (Today screen, the List's
// newest day and future-day guard, the Graph's days-within-limit window,
// the database's limit snapshot, the month shown at start-up) goes through
// [logicalToday]; nothing else should read the calendar date of
// `DateTime.now()` directly.
import 'package:intl/intl.dart';
import '../database/weight_entry.dart';

/// Local hour at which a new logical day starts (00:00–02:59 still count as
/// the previous day). Change here only; tests pin the boundary.
const int dayStartHour = 3;

/// The logical day [now] belongs to, as a date at 00:00 (no time part).
///
/// Calendar arithmetic (`DateTime(y, m, d - 1)`) instead of subtracting
/// hours, so month/year boundaries and DST change days stay correct.
DateTime logicalToday(DateTime now) {
  final back = now.hour < dayStartHour ? 1 : 0;
  return DateTime(now.year, now.month, now.day - back);
}

/// [logicalToday] as the database key `YYYY-MM-DD`.
String logicalTodayString(DateTime now) => dateToString(logicalToday(now));

/// True between 00:00 and [dayStartHour]: the calendar date already moved on
/// but the logical day has not (Today shows a hint then).
bool isBeforeDayStart(DateTime now) => now.hour < dayStartHour;

/// The next moment the logical day changes (the next [dayStartHour]:00).
DateTime nextDayStart(DateTime now) {
  final d = logicalToday(now);
  return DateTime(d.year, d.month, d.day + 1, dayStartHour);
}

/// Short date as shown in titles and the List: "Thu, Dec 24".
String shortDayLabel(DateTime day) => DateFormat('EEE, MMM d').format(day);

/// Hint on Today between 00:00 and 03:00. Short enough for one line at
/// 390 px; the date is not repeated (Today shows it right above).
/// [logicalDay] is kept so callers need not change.
String afterMidnightHint(DateTime logicalDay) =>
    'After midnight — this still counts as today until $dayStartHour:00';

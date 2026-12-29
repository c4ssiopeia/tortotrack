// Graph tab: the month chart (weights as dots, EMA trend line, coloured drop
// lines from trend to weight), plus the "Days on target, last 7 days" card
// (docs/v0.6/mockup/Graph*.dc.html).
//
// Design decision: the chart keeps its old layout and
// colours (`chartGoalColor`). The only chart change is the paint order: drop
// lines are drawn BEHIND the weight dots (see [_GraphChart]).
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../database/database.dart';
import '../database/weight_entry.dart';
import '../main.dart';
import '../src/logical_day.dart';
import '../src/month_header.dart';
import '../src/month_trend.dart';
import '../src/number_format.dart';
import '../src/text_measure.dart';
import '../src/theme.dart';

// ---------------------------------------------------------------------------
// Days on target: limit kept or goal reached (pure, unit-tested)
// ---------------------------------------------------------------------------

/// State of one category on one day.
enum DayLimitState {
  /// Logged day, category at or below its limit (no row = 0 tallies), or goal
  /// reached.
  within,

  /// Logged day, category above the limit valid on that day.
  over,

  /// Logged day, goal not reached. Drawn like [over] (v0.7.1).
  missed,

  /// Nothing logged that day (no weight, no tally) — never counts as within:
  /// an empty day may just as well mean "forgot to log".
  notLogged,
}

/// One row of the "Days on target" card.
class CategoryWeek {
  const CategoryWeek(this.category, this.days);

  final TallyCategory category;

  /// Oldest day first, newest (today) last.
  final List<DayLimitState> days;

  int get withinCount => days.where((d) => d == DayLimitState.within).length;
}

/// Window of the card (Lastenheft: "Tage im Limit der letzten 7 Tage").
const int daysWithinLimitWindow = 7;

/// Per-category days on target for the [window] days ending at [today].
///
/// Uses the shared day rule ([isDayLogged], [isDayWithinLimit], decision E11):
/// a day is logged if it has a weight entry or any tally; on a logged day a category without a
/// tally row has 0 tallies and is within its limit; unlogged days never count.
/// Over-limit uses the limit snapshot of that day (`limitAtDay`), so a later
/// limit change does not rewrite history. A goal needs its number of tallies;
/// on a logged day without a row it is judged by the category as it is now
/// (0 tallies leave no snapshot). "Just count" categories are left out — they
/// have nothing to be on target for.
List<CategoryWeek> categoryWeeks({
  required List<TallyCategory> activeCategories,
  required Iterable<TallyEntry> tallies,
  required Set<String> weightDates,
  required DateTime today,
  int window = daysWithinLimitWindow,
}) {
  final days = [
    for (var i = window - 1; i >= 0; i--)
      dateToString(DateTime(today.year, today.month, today.day - i)),
  ];
  final byDay = <String, List<TallyEntry>>{};
  for (final t in tallies) {
    (byDay[t.date] ??= []).add(t);
  }
  DayLimitState state(String d, TallyCategory c) {
    final entries = byDay[d] ?? const <TallyEntry>[];
    final hasWeight = weightDates.contains(d);
    if (!isDayLogged(entries, hasWeight: hasWeight)) {
      return DayLimitState.notLogged;
    }
    // Same day rule, applied to this category's rows only.
    final own = entries.where((e) => e.categoryId == c.id);
    if (isDayWithinLimit(own,
        hasWeight: true, // logged, see above
        goalCategoryIds: {if (c.kind == TallyKind.goal) c.id})) {
      return DayLimitState.within;
    }
    return own.any((e) => e.overLimit)
        ? DayLimitState.over
        : DayLimitState.missed;
  }

  return [
    for (final c in activeCategories)
      if (!c.archived && !c.justCount)
        CategoryWeek(c, [for (final d in days) state(d, c)]),
  ];
}

// ---------------------------------------------------------------------------
// Screen (loads data) — the look lives in [GraphBody]
// ---------------------------------------------------------------------------

/// Everything the Graph tab needs, loaded together from one database state.
class GraphData {
  const GraphData({
    required this.weights,
    required this.recentTallies,
    required this.activeCategories,
  });

  final List<WeightEntry> weights;

  /// Tally entries of the last [daysWithinLimitWindow] days.
  final List<TallyEntry> recentTallies;
  final List<TallyCategory> activeCategories;
}

class GraphScreen extends StatefulWidget {
  const GraphScreen({super.key, this.database, this.clock});

  /// Injectable for tests; defaults to the app-wide [db].
  final AppDatabase? database;

  /// "Now" source for the 7-day window. Defaults to the real clock.
  final DateTime Function()? clock;

  @override
  State<GraphScreen> createState() => _GraphScreenState();
}

class _GraphScreenState extends State<GraphScreen> {
  late final Stream<GraphData> _stream;

  AppDatabase get _db => widget.database ?? db;
  // Logical today (day starts at 03:00), as a date without time.
  DateTime _now() => logicalToday((widget.clock ?? DateTime.now)());

  @override
  void initState() {
    super.initState();
    monthNotifier.addListener(_onMonthChanged);
    // watchAllEntries() re-emits after every database change, tallies and
    // categories included, so the cards stay current while Today is used.
    _stream = _db.watchAllEntries().asyncMap((weights) async {
      final now = _now();
      final from = dateToString(DateTime(
          now.year, now.month, now.day - (daysWithinLimitWindow - 1)));
      return GraphData(
        weights: weights,
        recentTallies: await _db.getTalliesInRange(from, dateToString(now)),
        activeCategories: await _db.getActiveCategories(),
      );
    });
  }

  @override
  void dispose() {
    monthNotifier.removeListener(_onMonthChanged);
    super.dispose();
  }

  void _onMonthChanged() => setState(() {});

  bool get _isCurrentMonth {
    final now = _now();
    return monthNotifier.value.year == now.year &&
        monthNotifier.value.month == now.month;
  }

  void _prevMonth() {
    final m = monthNotifier.value;
    monthNotifier.value = DateTime(m.year, m.month - 1);
  }

  void _nextMonth() {
    if (!_isCurrentMonth) {
      final m = monthNotifier.value;
      monthNotifier.value = DateTime(m.year, m.month + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = monthNotifier.value;
    return Column(
      children: [
        MonthHeader(
          month: current,
          onPrev: _prevMonth,
          onNext: _isCurrentMonth ? null : _nextMonth,
          onTap: () => showMonthYearPicker(
            context,
            current,
            (dt) => monthNotifier.value = dt,
          ),
        ),
        Expanded(
          child: ValueListenableBuilder<WeightGoal>(
            valueListenable: goalNotifier,
            builder: (context, goal, _) => ValueListenableBuilder<bool>(
              valueListenable: useLbsNotifier,
              builder: (context, useLbs, _) =>
                  ValueListenableBuilder<DecimalSeparator>(
                valueListenable: decimalSeparatorNotifier,
                builder: (context, _, _) => StreamBuilder<GraphData>(
                  stream: _stream,
                  builder: (context, snapshot) {
                    final data = snapshot.data;
                    if (data == null) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return GraphBody(
                      month: current,
                      today: _now(),
                      data: data,
                      useLbs: useLbs,
                      goal: goal,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Scrollable content below the month header (pure view, used by
/// [GraphScreen] and the goldens).
class GraphBody extends StatelessWidget {
  const GraphBody({
    super.key,
    required this.month,
    required this.today,
    required this.data,
    required this.useLbs,
    required this.goal,
  });

  final DateTime month;
  final DateTime today;
  final GraphData data;
  final bool useLbs;
  final WeightGoal goal;

  /// Chart height (mockup: 300 px drawing area). Fixed instead of filling the
  /// page so the cards below always have room; the page scrolls if needed.
  static const double chartHeight = 300;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final allMap = {for (final e in data.weights) e.date: e.weightKg};
    // As on Today: entries after the logical today (wrong clock, import) have
    // their dot in the chart but do not shape the trend.
    final todayKey = dateToString(today);
    final trendMap = calculateTrend({
      for (final e in data.weights)
        if (e.date.compareTo(todayKey) <= 0) e.date: e.weightKg,
    });
    final changeText =
        monthChangeText(trendMap, month: month, today: today, useLbs: useLbs);
    final weeks = categoryWeeks(
      activeCategories: data.activeCategories,
      tallies: data.recentTallies,
      weightDates: allMap.keys.toSet(),
      today: today,
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        if (changeText != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              changeText,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: c.textMuted),
            ),
          ),
        const Divider(height: 1),
        SizedBox(
          height: chartHeight,
          child: _GraphChart(
            month: month,
            allMap: allMap,
            trendMap: trendMap,
            useLbs: useLbs,
            goal: goal,
          ),
        ),
        _Legend(
          weightColor: _weightColor(context),
          trendColor: _trendColor(context),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (weeks.isNotEmpty) ...[
                Text(
                  'Days on target, last 7 days',
                  style: TextStyle(
                    fontFamily: TortoFonts.heading,
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 10),
                DaysWithinLimitCard(weeks: weeks),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// Pre-v0.6 chart colours (owner override 1).
Color _weightColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? Colors.blue[300]!
        : Colors.blue[700]!;
Color _trendColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? Colors.orange[300]!
        : Colors.deepOrange;

/// The month chart, unchanged from v0.5.4 except for the bar order.
class _GraphChart extends StatelessWidget {
  const _GraphChart({
    required this.month,
    required this.allMap,
    required this.trendMap,
    required this.useLbs,
    required this.goal,
  });

  final DateTime month;
  final Map<String, double> allMap;
  final Map<String, double> trendMap;
  final bool useLbs;
  final WeightGoal goal;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final weightColor = _weightColor(context);
    final trendColor = _trendColor(context);
    final current = month;
    final prefix = DateFormat('yyyy-MM').format(current);
    final unit = useLbs ? 'lbs' : 'kg';

    final weightSpots = allMap.entries
        .where((e) => e.key.startsWith(prefix))
        .map((e) => FlSpot(
              DateTime.parse(e.key).day.toDouble(),
              _convert(e.value, useLbs),
            ))
        .toList()
      ..sort((a, b) => a.x.compareTo(b.x));

    // Split the trend into continuous segments. Each gap (day missing from
    // trendMap) ends the current segment. Segments with only 1 point are
    // dropped — a single isolated dot at the restart position is redundant
    // with the blue weight dot and causes bezier artefacts in fl_chart.
    final lastDay = DateTime(current.year, current.month + 1, 0).day;
    // Build segments from real entry days only. Virtual gap days contribute
    // to the EMA calculation but are not rendered — the line visits only
    // days where the user actually recorded a weight. A missing trendMap
    // value (long gap / restart) ends the segment; a virtual day is
    // silently skipped without breaking the segment.
    final trendSegments = <List<FlSpot>>[];
    List<FlSpot>? seg;
    for (int day = 1; day <= lastDay; day++) {
      final dateStr = DateFormat('yyyy-MM-dd')
          .format(DateTime(current.year, current.month, day));
      final val = trendMap[dateStr];
      final isReal = allMap.containsKey(dateStr);
      if (val == null) {
        if (seg != null) {
          if (seg.length >= 2) trendSegments.add(seg);
          seg = null;
        }
      } else if (isReal) {
        seg ??= [];
        seg.add(FlSpot(day.toDouble(), _convert(val, useLbs)));
      }
      // Virtual interpolated day: skip (don't add, don't break).
    }
    if (seg != null && seg.length >= 2) trendSegments.add(seg);

    if (allMap.isEmpty) {
      return const Center(
        child: Text(
          'No data yet.\nAdd weights on the Today tab.',
          textAlign: TextAlign.center,
        ),
      );
    }
    if (weightSpots.isEmpty && trendSegments.isEmpty) {
      return const Center(child: Text('No data for this month.'));
    }

    final trendBars = trendSegments
        .map((spots) => LineChartBarData(
              spots: spots,
              isCurved: true,
              curveSmoothness: 0.25,
              color: trendColor,
              barWidth: 2.5,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: false),
            ))
        .toList();

    // Build day→trendY lookup from all segments for drop lines.
    final trendByDay = <double, double>{
      for (final s in trendSegments.expand((s) => s)) s.x: s.y,
    };
    final dropLineBars = <LineChartBarData>[];
    for (final ws in weightSpots) {
      final trendY = trendByDay[ws.x];
      if (trendY == null) continue;
      // Skip zero-length drop lines (trend == weight at EMA restart point).
      if ((trendY - ws.y).abs() < 0.01) continue;
      final dayDate = DateTime(current.year, current.month, ws.x.toInt());
      final todayStr = DateFormat('yyyy-MM-dd').format(dayDate);
      final prevStr = DateFormat('yyyy-MM-dd')
          .format(dayDate.subtract(const Duration(days: 1)));
      final lineColor = chartGoalColor(
        currentTrend: trendMap[todayStr],
        previousTrend: trendMap[prevStr],
        goal: goal,
        isDark: isDark,
      );
      dropLineBars.add(LineChartBarData(
        spots: [FlSpot(ws.x, trendY), FlSpot(ws.x, ws.y)],
        isCurved: false,
        color: lineColor.withValues(alpha: 0.8),
        barWidth: 1.5,
        dotData: const FlDotData(show: false),
        belowBarData: BarAreaData(show: false),
      ));
    }
    final numDropBars = dropLineBars.length;
    final numTrendBars = trendBars.length;

    final allY = [
      ...weightSpots.map((s) => s.y),
      ...trendSegments.expand((s) => s).map((s) => s.y),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 24, 24, 8),
      child: LineChart(
        LineChartData(
          minX: 1,
          maxX: lastDay.toDouble(),
          minY: allY.reduce((a, b) => a < b ? a : b) - (useLbs ? 2 : 1),
          maxY: allY.reduce((a, b) => a > b ? a : b) + (useLbs ? 2 : 1),
          clipData: const FlClipData.all(),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(
              color: Theme.of(context).dividerColor,
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 52,
                getTitlesWidget: (value, meta) {
                  if (value == meta.min || value == meta.max) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    formatNumber(value),
                    style: Theme.of(context).textTheme.labelSmall,
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 7,
                getTitlesWidget: (value, meta) => Text(
                  value.toInt().toString(),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            getTouchedSpotIndicator: (barData, spotIndexes) {
              // No tap indicator dots/lines on any bar —
              // the tooltip bubble is enough on Android.
              return spotIndexes.map((_) => null).toList();
            },
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) =>
                  Theme.of(context).colorScheme.surfaceContainerHighest,
              getTooltipItems: (spots) => spots.map((spot) {
                // Layout: drop lines first, then trend segments, weight last.
                if (spot.barIndex < numDropBars) return null;
                final isTrend = spot.barIndex < numDropBars + numTrendBars;
                return LineTooltipItem(
                  '${isTrend ? 'Trend' : 'Weight'}: '
                  '${formatNumber(spot.y)} $unit',
                  TextStyle(
                    color: isTrend ? trendColor : weightColor,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                );
              }).toList(),
            ),
          ),
          // Paint order = list order: fl_chart draws each bar's line and dots
          // before the next bar. Drop lines therefore come FIRST so the trend
          // line and the weight dots are painted over them (v0.6 fix: the
          // sticks used to cut through the dots).
          lineBarsData: [
            // 0..numDropBars-1: vertical sticks (trend → weight)
            ...dropLineBars,
            // next numTrendBars: trend segments
            ...trendBars,
            // last: weight dots — no connecting line
            LineChartBarData(
              spots: weightSpots,
              isCurved: false,
              color: weightColor,
              barWidth: 0,
              dotData: FlDotData(
                show: true,
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 4,
                  color: weightColor,
                  strokeWidth: 2,
                  strokeColor: isDark ? Colors.black : Colors.white,
                ),
              ),
              belowBarData: BarAreaData(show: false),
            ),
          ],
        ),
      ),
    );
  }
}

double _convert(double kg, bool useLbs) => useLbs ? kg * 2.20462 : kg;

class _Legend extends StatelessWidget {
  const _Legend({required this.weightColor, required this.trendColor});
  final Color weightColor;
  final Color trendColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _Dot(color: weightColor),
          const SizedBox(width: 6),
          const Text('Weight'),
          const SizedBox(width: 20),
          _Dot(color: trendColor),
          const SizedBox(width: 6),
          const Text('Trend (EMA)'),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

/// "Days on target, last 7 days": one row per category with a number, with its
/// full name, 7 small squares (oldest left) and "x of 7".
///
/// The squares of all rows stand exactly below each other: every "x of 7" gets
/// the width of the widest one. Where that leaves too little room for the names
/// (narrow phone with a large font), the squares move below the name.
class DaysWithinLimitCard extends StatelessWidget {
  const DaysWithinLimitCard({super.key, required this.weeks});

  final List<CategoryWeek> weeks;

  static const double _gap = 10;

  /// Least room for a name beside the squares, at normal font size.
  static const double _minNameWidth = 80;

  static String _countText(int count, int days) => '$count of $days';

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final countStyle = TextStyle(fontSize: 14, color: c.textMuted);
    // Every possible count, not only those shown, so that the squares do not
    // move from one day to the next either.
    var countWidth = 0.0;
    var marksWidth = 0.0;
    for (final days in {for (final w in weeks) w.days.length}) {
      for (var n = 0; n <= days; n++) {
        countWidth = math.max(countWidth,
            measureText(context, _countText(n, days), countStyle).width);
      }
      marksWidth = math.max(marksWidth, _DayMarks.widthOf(days));
    }
    countWidth = countWidth.ceilToDouble();
    final minNameWidth =
        MediaQuery.textScalerOf(context).scale(_minNameWidth);

    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: LayoutBuilder(builder: (context, box) {
        final beside = box.maxWidth - _gap - marksWidth - _gap - countWidth >=
            minNameWidth;

        Widget row(CategoryWeek w) {
          final name = Text(
            w.category.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w600, color: c.text),
          );
          final result = [
            _DayMarks(days: w.days),
            const SizedBox(width: _gap),
            SizedBox(
              width: countWidth,
              child: Text(_countText(w.withinCount, w.days.length),
                  maxLines: 1, textAlign: TextAlign.right, style: countStyle),
            ),
          ];
          if (beside) {
            return Row(children: [
              Expanded(child: name),
              const SizedBox(width: _gap),
              ...result,
            ]);
          }
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [name, const SizedBox(height: 4), Row(children: result)],
          );
        }

        return Column(
          children: [
            for (final w in weeks)
              Semantics(
                label: '${w.category.name}: ${w.withinCount} of '
                    '${w.days.length} days on target',
                excludeSemantics: true,
                child: ConstrainedBox(
                  // Grows with a name on two lines or a large font.
                  constraints: const BoxConstraints(minHeight: 38),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: row(w),
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}

/// The squares of one row, oldest day left.
class _DayMarks extends StatelessWidget {
  const _DayMarks({required this.days});

  final List<DayLimitState> days;

  static const double _gap = 4;

  static double widthOf(int days) =>
      days * _DayMark.size + math.max(0, days - 1) * _gap;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, d) in days.indexed) ...[
            if (i > 0) const SizedBox(width: _gap),
            _DayMark(state: d),
          ],
        ],
      );
}

class _DayMark extends StatelessWidget {
  const _DayMark({required this.state});

  final DayLimitState state;

  static const double size = 11;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final (border, fill) = switch (state) {
      DayLimitState.within => (c.tallyInLimit, c.tallyInLimit),
      DayLimitState.over ||
      DayLimitState.missed =>
        (c.tallyOverLimit, Colors.transparent),
      DayLimitState.notLogged => (c.tallyEmpty, Colors.transparent),
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: border, width: 2),
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}

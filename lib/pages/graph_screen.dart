// Graph tab: the month chart (weights as dots, EMA trend line, coloured drop
// lines from trend to weight), plus — new in v0.6 — a trend hint and the
// "Days on target, last 7 days" card (docs/v0.6/mockup/Graph*.dc.html).
//
// Design decision: the chart keeps its old layout and
// colours (`chartGoalColor`). The only chart change is the paint order: drop
// lines are drawn BEHIND the weight dots (see [_GraphChart]).
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../database/database.dart';
import '../database/weight_entry.dart';
import '../main.dart';
import '../src/limits.dart';
import '../src/logical_day.dart';
import '../src/month_header.dart';
import '../src/number_format.dart';
import '../src/tally_labels.dart';
import '../src/theme.dart';

// ---------------------------------------------------------------------------
// Trend hint (pure, unit-tested)
// ---------------------------------------------------------------------------

/// Which hint the card below the chart shows.
enum TrendHintKind {
  /// Less than [minTrendDaysForHint] days of trend — too early to judge.
  notEnoughData,

  /// Newest weight is more than [staleAfterDays] days old — the trend text
  /// would describe the past, so the hint asks for a new weigh-in instead.
  stale,

  /// Lose/gain goal but the trend moved less than [plateauThresholdKg] in
  /// [plateauDays] days (Lastenheft: suggest an adjustment).
  plateau,

  /// Trend over the last week moves toward the goal.
  towardGoal,

  /// Trend over the last week moves away from the goal.
  awayFromGoal,

  /// Flat week, or goal "maintain".
  steady,
}

/// Trend days needed before the app comments on the direction. One week is
/// the window the hint compares, so less than that would compare noise.
const int minTrendDaysForHint = 8;

/// Days without a new weight after which the trend hint counts as stale.
const int staleAfterDays = 7;

/// Picks the hint for a trend map ('YYYY-MM-DD' → kg, from `calculateTrend`)
/// as seen on [today].
///
/// Order matters: an outdated trend (newest value — always a real weight —
/// older than [staleAfterDays]) beats everything, because any statement about
/// it would be old news; a 3-week plateau beats the 1-week direction, because
/// a tiny wobble inside a plateau would otherwise read as "still falling".
TrendHintKind selectTrendHint(
    Map<String, double> trend, WeightGoal goal, {required DateTime today}) {
  if (trend.isEmpty) return TrendHintKind.notEnoughData;
  final dates = trend.keys.toList()..sort();
  final last = stringToDate(dates.last);
  final todayDate = DateTime(today.year, today.month, today.day);
  if (DateTime(last.year, last.month, last.day + staleAfterDays)
      .isBefore(todayDate)) {
    return TrendHintKind.stale;
  }
  if (trend.length < minTrendDaysForHint) return TrendHintKind.notEnoughData;
  if (goal != WeightGoal.maintain && isPlateau(trend)) {
    return TrendHintKind.plateau;
  }
  final weekAgo = dateToString(DateTime(last.year, last.month, last.day - 7));
  // Newest value on or before the day one week back.
  final refKey = dates.lastWhere((d) => d.compareTo(weekAgo) <= 0,
      orElse: () => dates.first);
  return switch (goalDirection(trend[dates.last], trend[refKey], goal)) {
    true => TrendHintKind.towardGoal,
    false => TrendHintKind.awayFromGoal,
    null => TrendHintKind.steady,
  };
}

/// Wording of one hint: bold lead sentence, normal follow-up and an optional
/// link label (opens Settings, where "Suggested limits" lives).
typedef TrendHintText = ({String lead, String body, String? link});

/// Texts for [kind]. First variant is the mockup's ("Your trend is still
/// falling. Nothing to change right now."); the plateau text follows the
/// Lastenheft ("bei 3 Wochen Stillstand (unter 0,2 kg) eine Anpassung
/// vorschlagen") and suggests a small change of 100 kcal a day.
TrendHintText trendHintText(TrendHintKind kind, WeightGoal goal,
    {bool useLbs = false}) {
  final losing = goal != WeightGoal.gain;
  final threshold = useLbs
      ? '${formatNumber(plateauThresholdKg * 2.20462, decimals: 1)} lbs'
      : '${formatNumber(plateauThresholdKg, decimals: 1)} kg';
  return switch (kind) {
    TrendHintKind.notEnoughData => (
        lead: 'Keep weighing every day.',
        body: 'The trend needs a week or two of weights before it says much.',
        link: null,
      ),
    TrendHintKind.stale => (
        lead: 'No new weight for over a week.',
        body: 'Weigh in again to bring your trend up to date.',
        link: null,
      ),
    TrendHintKind.plateau => (
        lead: 'Your trend has hardly moved for 3 weeks.',
        body: 'It changed less than $threshold. Try eating about 100 kcal '
            '${losing ? 'less' : 'more'} a day.',
        link: 'Suggested limits',
      ),
    TrendHintKind.towardGoal => (
        lead: 'Your trend is still ${losing ? 'falling' : 'rising'}.',
        body: 'Nothing to change right now.',
        link: null,
      ),
    TrendHintKind.awayFromGoal => (
        lead: 'Your trend is ${losing ? 'rising' : 'falling'}.',
        body: 'Look at the days off target below. '
            'One week is short, so give it time before changing anything.',
        link: null,
      ),
    TrendHintKind.steady => goal == WeightGoal.maintain
        ? (
            lead: 'Your trend is steady.',
            body: 'That is what maintaining looks like.',
            link: null,
          )
        : (
            lead: 'Your trend is flat this week.',
            body: 'Water can hide progress for days. Keep going.',
            link: null,
          ),
  };
}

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

  /// Logged day, goal not reached. Neutral, never the over-limit colour.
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

/// Mockup hint-card background (#F3E3BC / #3B321E); not a theme role because
/// only this card uses it.
Color _hintBackground(bool isDark) =>
    isDark ? const Color(0xFF3B321E) : const Color(0xFFF3E3BC);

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
    final trendMap = calculateTrend(allMap);
    final prefix = DateFormat('yyyy-MM').format(month);
    final unit = useLbs ? 'lbs' : 'kg';
    final rateText = _rateText(trendMap, prefix, useLbs, unit);
    final weeks = categoryWeeks(
      activeCategories: data.activeCategories,
      tallies: data.recentTallies,
      weightDates: allMap.keys.toSet(),
      today: today,
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        if (rateText != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              rateText,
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
              TrendHintCard(
                hint: trendHintText(
                    selectTrendHint(trendMap, goal, today: today), goal,
                    useLbs: useLbs),
              ),
              if (weeks.isNotEmpty) ...[
                const SizedBox(height: 14),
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

String? _rateText(
    Map<String, double> trendMap, String prefix, bool useLbs, String unit) {
  final monthTrend = trendMap.entries
      .where((e) => e.key.startsWith(prefix))
      .toList()
    ..sort((a, b) => a.key.compareTo(b.key));

  if (monthTrend.length < 2) return null;

  final first = monthTrend.first.value;
  final last = monthTrend.last.value;
  final days = DateTime.parse(monthTrend.last.key)
      .difference(DateTime.parse(monthTrend.first.key))
      .inDays;
  if (days == 0) return null;

  final totalChange = _convert(last - first, useLbs);
  final perWeek = totalChange / days * 7;
  final sign = totalChange >= 0 ? '+' : '';
  final signW = perWeek >= 0 ? '+' : '';

  return 'This month: $sign${formatNumber(totalChange)} $unit  '
      '($signW${formatNumber(perWeek)} $unit/week)';
}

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

/// Gold hint card below the chart (mockup: 16 px radius, 12/16 padding,
/// 15/21 text, bold lead sentence). The optional link switches to the
/// Settings tab, where "Suggested limits" is listed.
class TrendHintCard extends StatelessWidget {
  const TrendHintCard({super.key, required this.hint});

  final TrendHintText hint;

  /// Index of the Settings tab in the app shell (Today, List, Graph, Settings).
  static const int settingsTabIndex = 3;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final link = hint.link;
    return Container(
      decoration: BoxDecoration(
        color: _hintBackground(isDark),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: hint.lead,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              TextSpan(text: ' ${hint.body}'),
            ]),
            style: TextStyle(fontSize: 15, height: 21 / 15, color: c.text),
          ),
          if (link != null)
            Semantics(
              link: true,
              child: InkWell(
                onTap: () => DefaultTabController.maybeOf(context)
                    ?.animateTo(settingsTabIndex),
                child: ConstrainedBox(
                  // 44 px touch target like the mockup's buttons.
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: 1,
                    child: Text(
                      link,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: c.link,
                        decoration: TextDecoration.underline,
                        decorationColor: c.link,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Days on target, last 7 days": one row per category with a number, with 7
/// small squares (oldest left) and "x of 7".
class DaysWithinLimitCard extends StatelessWidget {
  const DaysWithinLimitCard({super.key, required this.weeks});

  final List<CategoryWeek> weeks;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Column(
        children: [
          for (final w in weeks)
            Semantics(
              label: '${w.category.name}: ${w.withinCount} of '
                  '${w.days.length} days on target',
              excludeSemantics: true,
              child: SizedBox(
                height: 38,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        // Same short label as the List's tally text.
                        tallyShortName(w.category),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: c.text),
                      ),
                    ),
                    const SizedBox(width: 10),
                    for (var i = 0; i < w.days.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      _DayMark(state: w.days[i]),
                    ],
                    const SizedBox(width: 10),
                    Text('${w.withinCount} of ${w.days.length}',
                        style: TextStyle(fontSize: 14, color: c.textMuted)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayMark extends StatelessWidget {
  const _DayMark({required this.state});

  final DayLimitState state;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final (border, fill) = switch (state) {
      DayLimitState.within => (c.tallyInLimit, c.tallyInLimit),
      DayLimitState.over => (c.tallyOverLimit, Colors.transparent),
      DayLimitState.missed => (c.textMuted, Colors.transparent),
      DayLimitState.notLogged => (c.tallyEmpty, Colors.transparent),
    };
    return Container(
      width: 11,
      height: 11,
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: border, width: 2),
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}

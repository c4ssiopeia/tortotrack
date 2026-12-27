// List tab: one row per day of the selected month (newest first) with the
// weight, the trend and — new in v0.6 — the day's tallies as short text
// ("Oil 2 · Nuts 1"). Layout and colours: docs/v0.6/mockup/List*.dc.html.
//
// The old "+" icon on empty rows and the floating add button are gone
// (Lastenheft "List: Plus-Button entfällt"). Tapping a day (today or past,
// never future) opens the day sheet (v0.6.1, lib/widgets/day_sheet.dart):
// weight and tallies of that day, saved immediately, and "Delete…". Rows have
// no swipe action, so a horizontal swipe always switches tabs (v0.7).
import 'package:flutter/material.dart';
import '../database/database.dart';
import '../database/weight_entry.dart';
import '../main.dart';
import '../src/month_header.dart';
import '../src/number_format.dart';
import '../src/logical_day.dart';
import '../src/tally_labels.dart';
import '../src/theme.dart';
import '../widgets/day_sheet.dart';

String _unitLabel(bool useLbs) => useLbs ? 'lbs' : 'kg';

double _toKg(double value, bool useLbs) =>
    useLbs ? value / 2.20462 : value;

// ---------------------------------------------------------------------------
// Screen (loads data) — the look lives in [MonthDayList]
// ---------------------------------------------------------------------------

/// Everything the List needs for one month, loaded together so weights and
/// tallies are always from the same database state.
class ListData {
  const ListData({
    required this.weights,
    required this.tallies,
    required this.categories,
  });

  /// All weights (the trend needs history from earlier months).
  final List<WeightEntry> weights;

  /// Tally entries of the shown month.
  final List<TallyEntry> tallies;

  /// All categories, archived included (old tallies keep their names).
  final List<TallyCategory> categories;
}

/// Plausible body weight range for manual entry, in kg. Catches typos such
/// as "8.5" or "815" and rejects 0/negative values.
const double minWeightKg = 20;
const double maxWeightKg = 500;

/// Validates a typed weight; returns an error text or `null`. (Rule of the
/// pre-v0.6.1 edit dialog, kept and tested; the day sheet's weight card
/// uses the same 20–500 kg range.) Accepts "," or "." as decimal separator. The range check is done
/// in kg, so with lbs active the limits are about 44–1102 lbs.
String? validateWeightInput(String? value, bool useLbs) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return 'Please enter a weight.';
  final parsed = double.tryParse(text.replaceAll(',', '.'));
  if (parsed == null || !parsed.isFinite) {
    return "Enter a number like '100.00', '98,95' or '80'.";
  }
  final kg = _toKg(parsed, useLbs);
  if (kg < minWeightKg - 1e-9 || kg > maxWeightKg + 1e-9) {
    final lo = useLbs ? minWeightKg * 2.20462 : minWeightKg;
    final hi = useLbs ? maxWeightKg * 2.20462 : maxWeightKg;
    final unit = _unitLabel(useLbs);
    return 'Enter a weight between ${lo.round()} and ${hi.round()} $unit.';
  }
  return null;
}

class TableScreen extends StatefulWidget {
  const TableScreen({super.key, this.database, this.clock});

  /// Injectable for tests; defaults to the app-wide [db].
  final AppDatabase? database;

  /// "Now" source; decides which days are visible. Defaults to the real clock.
  final DateTime Function()? clock;

  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> {
  late Stream<ListData> _stream;

  AppDatabase get _db => widget.database ?? db;
  // Logical today (day starts at 03:00), as a date without time.
  DateTime _now() => logicalToday((widget.clock ?? DateTime.now)());

  @override
  void initState() {
    super.initState();
    monthNotifier.addListener(_onMonthChanged);
    _stream = _watch();
  }

  @override
  void dispose() {
    monthNotifier.removeListener(_onMonthChanged);
    super.dispose();
  }

  void _onMonthChanged() => setState(() => _stream = _watch());

  // watchAllEntries() re-emits after every database change (weights AND
  // tallies share one change signal), so the tallies are re-read with it.
  Stream<ListData> _watch() {
    final m = monthNotifier.value;
    final from = dateToString(DateTime(m.year, m.month, 1));
    final to = dateToString(DateTime(m.year, m.month + 1, 0));
    return _db.watchAllEntries().asyncMap((weights) async => ListData(
          weights: weights,
          tallies: await _db.getTalliesInRange(from, to),
          categories: await _db.getAllCategories(),
        ));
  }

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
    return ValueListenableBuilder<WeightGoal>(
      valueListenable: goalNotifier,
      builder: (context, goal, _) => ValueListenableBuilder<bool>(
        valueListenable: useLbsNotifier,
        builder: (context, useLbs, _) => ValueListenableBuilder<DecimalSeparator>(
          valueListenable: decimalSeparatorNotifier,
          builder: (context, _, _) => _buildBody(context, useLbs, goal),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, bool useLbs, WeightGoal goal) {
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
          child: StreamBuilder<ListData>(
            stream: _stream,
            builder: (context, snapshot) {
              final data = snapshot.data;
              if (data == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return MonthDayList(
                month: current,
                today: _now(),
                data: data,
                useLbs: useLbs,
                goal: goal,
                onEdit: (day, _) => showDaySheet(context,
                    database: _db, day: day, today: _now()),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Neutral trend text in the List. The mockup uses a darker gold than the
/// chart/trend accent in light mode (#80590E) because 13 px text in #C48A1E
/// on white is too low in contrast; dark mode uses the accent itself.
Color _neutralTone(TortoColors c, bool isDark) =>
    isDark ? c.trendLine : const Color(0xFF80590E);

/// The day rows of one month (pure view, used by [TableScreen] and goldens).
class MonthDayList extends StatelessWidget {
  const MonthDayList({
    super.key,
    required this.month,
    required this.today,
    required this.data,
    required this.useLbs,
    required this.goal,
    required this.onEdit,
  });

  final DateTime month;
  final DateTime today;
  final ListData data;
  final bool useLbs;
  final WeightGoal goal;

  /// Tap on a row: open that day (weight `null` = no weight yet). Only
  /// called for days [canEditDay] allows; future days are not listed.
  final void Function(DateTime day, double? weightKg) onEdit;

  /// Row height from the mockup.
  static const double rowHeight = 64;

  // Days of [month] up to and including today ([canEditDay]), newest first.
  List<DateTime> _days() {
    final todayDate = DateTime(today.year, today.month, today.day);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    return [
      for (var d = lastDay; d >= 1; d--)
        if (canEditDay(DateTime(month.year, month.month, d), todayDate))
          DateTime(month.year, month.month, d),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allMap = {for (final e in data.weights) e.date: e.weightKg};
    final (:trend, :estimates) = calculateTrendWithEstimates(allMap);
    final talliesByDay = <String, List<TallyEntry>>{};
    for (final t in data.tallies) {
      talliesByDay.putIfAbsent(t.date, () => []).add(t);
    }
    final days = _days();

    return ColoredBox(
      color: c.card,
      child: ListView.builder(
        itemCount: days.length,
        itemBuilder: (context, i) {
          final day = days[i];
          final dateStr = dateToString(day);
          final weight = allMap[dateStr];
          final parts = tallyTextParts(
              talliesByDay[dateStr] ?? const [], data.categories);
          final isWeekend = day.weekday == DateTime.saturday ||
              day.weekday == DateTime.sunday;
          final label = dayLabel(day, today);

          String? trendText;
          Color tone = _neutralTone(c, isDark);
          if (weight != null) {
            final t = trend[dateStr];
            if (t != null) {
              trendText = 'trend ${formatNumber(_display(t))}';
              final prev = trend[dateToString(
                  DateTime(day.year, day.month, day.day - 1))];
              final dir = goalDirection(t, prev, goal);
              tone = switch (dir) {
                true => c.towardGoal,
                false => c.awayFromGoal,
                null => _neutralTone(c, isDark),
              };
            }
          } else if (estimates[dateStr] != null) {
            trendText = '~${formatWeight(estimates[dateStr]!, useLbs)}';
          }

          return _DayRow(
            label: label,
            parts: parts,
            trendText: trendText,
            trendTone: tone,
            weightText: weight == null ? null : formatNumber(_display(weight)),
            background: isWeekend ? c.background : c.card,
            onTap: () => onEdit(day, weight),
          );
        },
      ),
    );
  }

  double _display(double kg) => useLbs ? kg * 2.20462 : kg;
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.label,
    required this.parts,
    required this.trendText,
    required this.trendTone,
    required this.weightText,
    required this.background,
    required this.onTap,
  });

  final String label;
  final List<TallyTextPart> parts;
  final String? trendText;
  final Color trendTone;
  final String? weightText;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final muted = TextStyle(fontSize: 13, color: c.textMuted, height: 1.2);
    final tallies = parts.isEmpty
        ? Text(noTalliesText, style: muted, maxLines: 1)
        : Text.rich(
            TextSpan(children: [
              for (var i = 0; i < parts.length; i++) ...[
                if (i > 0) const TextSpan(text: tallySeparator),
                TextSpan(
                  text: parts[i].label,
                  style: parts[i].overLimit
                      ? TextStyle(
                          color: c.tallyOverLimit, fontWeight: FontWeight.w600)
                      : null,
                ),
              ],
            ]),
            style: muted,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );

    return Material(
      color: background,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: MonthDayList.rowHeight,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(color: Theme.of(context).dividerColor)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: c.text)),
                    const SizedBox(height: 3),
                    tallies,
                  ],
                ),
              ),
              if (trendText != null) ...[
                const SizedBox(width: 12),
                Text(trendText!,
                    style: TextStyle(fontSize: 13, color: trendTone)),
              ],
              const SizedBox(width: 12),
              SizedBox(
                width: 76,
                // No weight yet: a muted "+" invites adding one (owner
                // playtest: rows without any mark looked inert).
                child: Text(
                  weightText ?? '+',
                  key: weightText == null ? const Key('listRowAdd') : null,
                  textAlign: TextAlign.right,
                  // Mockup: Figtree 17/600 (not the heading font).
                  style: TextStyle(
                      fontFamily: TortoFonts.body,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: weightText == null ? c.textMuted : c.text),
                ),
              ),
              // No chevron (owner decision E29: extra symbols are noise).
              // Every listed row still opens the day sheet; the muted "+"
              // on days without a weight is the only cue.
            ],
          ),
        ),
      ),
    );
  }
}

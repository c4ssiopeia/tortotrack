// Today tab (start page of v0.6): trend weight in the turtle shell, today's weight
// and the tallies of the day. Layout: docs/v0.6/mockup/Today.dc.html.
import 'dart:async';
import 'package:flutter/material.dart';
import '../database/database.dart';
import '../database/weight_entry.dart';
import '../main.dart';
import 'limits_screen.dart';
import 'why_screen.dart' show openExternalLink;
import '../src/logical_day.dart';
import '../src/number_format.dart';
import '../src/tally_presets.dart';
import '../src/theme.dart';
import '../src/update_check.dart';
import '../src/weekly_trend.dart';
import '../src/weight_input.dart';
import '../widgets/category_sheet.dart';
import '../widgets/tally_row.dart';
import '../widgets/today_palette.dart';
import '../widgets/turtle_shell.dart';
import '../widgets/weight_entry_sheet.dart';
import '../widgets/weight_today_panel.dart';

/// Opens the "Suggested limits" page. See [TodayScreen.onOpenSuggestedLimits].
/// May return a future that completes when the page is closed; Today then
/// re-checks whether new limits should be offered.
typedef SuggestedLimitsOpener = FutureOr<void> Function(BuildContext context);

/// Decides whether Today shows the "get new limits?" hint.
/// See [TodayScreen.checkNewLimits].
typedef NewLimitsCheck = Future<bool> Function();

/// Text of the non-blocking hint on Today (Lastenheft: offer new limits at
/// a 5 kg change, never change them silently).
const String newLimitsHintText =
    'Your weight changed by 5 kg or more — get new limits?';

/// Everything the turtle panel and today's weight need, derived from all
/// weight entries. Pure data so it can be unit-tested without widgets.
class TodayTrend {
  const TodayTrend({
    required this.trend,
    required this.todayKg,
  });

  /// Trend weight (EMA) on the newest day up to today and its change.
  final WeeklyTrend trend;

  /// Weight stored for today (`null` = none yet).
  final double? todayKg;

  /// Trend weight a typed weight is compared with; `null` = none. On the
  /// first day of a trend it is only today's own weight, which says nothing
  /// about whether that weight was typed correctly.
  double? get referenceKg =>
      trend.isFirstDay && todayKg != null ? null : trend.latestKg;
}

/// Computes [TodayTrend] with the existing Hacker's Diet EMA
/// ([calculateTrend]); entries after [today] (clock changes) are ignored.
TodayTrend computeTodayTrend(List<WeightEntry> entries, String today) {
  final weights = <String, double>{
    for (final e in entries)
      if (e.date.compareTo(today) <= 0) e.date: e.weightKg,
  };
  return TodayTrend(
    trend: weeklyTrend(calculateTrend(weights), today),
    todayKg: weights[today],
  );
}

/// Start tab of the app.
class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    this.database,
    this.clock,
    this.onOpenSuggestedLimits,
    this.checkNewLimits,
    this.updateChecker,
  });

  /// Defaults to the app-wide [db]; tests inject an in-memory database.
  final AppDatabase? database;

  /// Decides which day is "today" (logical day, starts at 03:00: see
  /// lib/src/logical_day.dart); defaults to [DateTime.now]. Tests inject a
  /// fixed time so screenshots never depend on the real date.
  final DateTime Function()? clock;

  /// Called by the "Suggested limits" link and the new-limits hint. The app
  /// wires [openSuggestedLimits] in lib/main.dart; `null` falls back to the
  /// same function. Tests inject a counter.
  final SuggestedLimitsOpener? onOpenSuggestedLimits;

  /// Whether to show the "get new limits?" hint. `null` = the real check:
  /// [shouldOfferNewLimits] with the trend of [database] and the limits
  /// basis stored by the Suggested limits page. It only decides about the
  /// hint; Today never changes limits by itself.
  final NewLimitsCheck? checkNewLimits;

  /// Automatic update check on start (decision E25). `null` = no check:
  /// only the app shell (lib/main.dart) passes the real checker, so tests
  /// and goldens never touch the network unless they inject a fake.
  final UpdateChecker? updateChecker;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> with WidgetsBindingObserver {
  late AppDatabase _db;
  late String _today;
  // True between 00:00 and 03:00 (shows the "still counts as" hint).
  late bool _beforeDayStart;
  Timer? _dayTimer;
  late Stream<List<WeightEntry>> _entries;
  late Stream<List<TallyCategory>> _categories;
  late Stream<List<TallyEntry>> _tallies;
  StreamSubscription<void>? _entriesSub;
  bool _offerNewLimits = false;
  // Only the newest check may set [_offerNewLimits]; an older one that
  // finishes later would otherwise show a stale answer.
  int _checkSerial = 0;
  // Newer version found by the automatic update check; shown as a banner.
  SemVer? _update;
  // The weight sheet is open or opening (guards double taps).
  bool _editingWeight = false;

  DateTime _clockNow() => (widget.clock ?? DateTime.now)();
  String _now() => logicalTodayString(_clockNow());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _db = widget.database ?? db;
    _today = _now();
    _beforeDayStart = isBeforeDayStart(_clockNow());
    _scheduleDayTimer();
    _entries = _db.watchAllEntries();
    _categories = _db.watchActiveCategories();
    _tallies = _db.watchTalliesForDate(_today);
    // A new or edited weight (here or in the List tab) can move the trend
    // past the 5 kg threshold, so every change of the entries re-checks.
    _entriesSub = _db.watchAllEntries().listen((_) => _refreshNewLimits());
    _checkForUpdate();
  }

  // Once per app start; UpdateChecker itself limits requests to one per
  // 24 h and respects the setting. Silent on every failure.
  Future<void> _checkForUpdate() async {
    final checker = widget.updateChecker;
    if (checker == null) return;
    final found = await checker.autoCheck();
    if (!mounted || found == null) return;
    setState(() => _update = found);
  }

  Future<void> _dismissUpdate() async {
    final v = _update;
    if (v == null) return;
    setState(() => _update = null);
    try {
      await widget.updateChecker?.dismiss(v);
    } on Exception {
      // The banner is gone for this session either way.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _entriesSub?.cancel();
    _dayTimer?.cancel();
    super.dispose();
  }

  Future<bool> _defaultCheck() => shouldOfferNewLimits(
        deps: LimitsDeps(
          loadTrendKg: () async => latestTrendKg(await _db.getAllEntries()),
        ),
      );

  Future<void> _refreshNewLimits() async {
    final serial = ++_checkSerial;
    bool offer;
    try {
      offer = await (widget.checkNewLimits ?? _defaultCheck)();
    } on Exception {
      // The hint is optional; if the stored basis cannot be read, show none.
      offer = false;
    }
    if (!mounted || serial != _checkSerial || offer == _offerNewLimits) return;
    setState(() => _offerNewLimits = offer);
  }

  // The app may stay open over night; re-check the day when it comes back
  // to the foreground and at the next boundary while it stays visible:
  // midnight (the "still counts as" hint appears) and 03:00 (the logical
  // day changes, so tallies go to the new day).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _refreshNewLimits();
    _refreshDay();
  }

  void _scheduleDayTimer() {
    _dayTimer?.cancel();
    final now = _clockNow();
    final next = isBeforeDayStart(now)
        ? DateTime(now.year, now.month, now.day, dayStartHour)
        : DateTime(now.year, now.month, now.day + 1);
    // +1 s so the timer never fires a hair before the boundary.
    // Same checks as on resume: the new day may also change the limit offer.
    _dayTimer = Timer(next.difference(now) + const Duration(seconds: 1), () {
      if (!mounted) return;
      _refreshNewLimits();
      _refreshDay();
    });
  }

  void _refreshDay() {
    if (!mounted) return;
    _scheduleDayTimer();
    final now = _now();
    final before = isBeforeDayStart(_clockNow());
    if (now == _today && before == _beforeDayStart) return;
    setState(() {
      _beforeDayStart = before;
      if (now != _today) {
        _today = now;
        _tallies = _db.watchTalliesForDate(_today);
      }
    });
  }

  Future<void> _openLimits() async {
    await (widget.onOpenSuggestedLimits ?? openSuggestedLimits)(context);
    // "Use these limits" stores a new basis, so the hint may be gone now.
    await _refreshNewLimits();
  }

  /// − and + on today's weight. An older "Undo" would no longer fit.
  Future<void> _stepWeight(double kg) {
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    return _db.upsertEntry(_today, kg);
  }

  /// Opens the sheet and stores what was decided there. Everything belongs to
  /// the day the sheet was opened on, even if 03:00 passes in between (like
  /// the List's day sheet), and still works if the tab was left meanwhile.
  Future<void> _editWeight(TodayTrend t, Rect area) async {
    if (_editingWeight) return;
    _editingWeight = true;
    final day = _today;
    final database = _db;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final palette = TodayPalette.of(context);
    final rules =
        WeightRules(useLbs: useLbsNotifier.value, trendKg: t.referenceKg);
    messenger?.hideCurrentSnackBar();
    try {
      final before = (await database.getEntryForDate(day))?.weightKg;
      if (!mounted) return;
      final decision = await showWeightEntrySheet(context,
          storedKg: before, rules: rules, area: area);
      final double? after;
      switch (decision) {
        case null:
          return;
        case SaveWeight(:final kg):
          if (before != null && rules.fromKg(before) == rules.fromKg(kg)) {
            return; // unchanged
          }
          await database.upsertEntry(day, kg);
          after = kg;
        case RemoveWeight():
          await database.deleteEntry(day);
          after = null;
      }
      messenger?.showSnackBar(weightUndoBar(
        after == null
            ? 'Weight removed'
            : 'Saved ${rules.label(rules.fromKg(after))}',
        palette: palette,
        onUndo: () => _undoWeight(database, messenger, day,
            from: after, to: before),
      ));
    } catch (_) {
      messenger
          ?.showSnackBar(const SnackBar(content: Text(weightNotChangedText)));
    } finally {
      _editingWeight = false;
    }
  }

  /// Puts the exact earlier weight back, unless the day was changed elsewhere
  /// (for example in the List) since then.
  static Future<void> _undoWeight(
      AppDatabase database, ScaffoldMessengerState messenger, String day,
      {required double? from, required double? to}) async {
    try {
      final now = (await database.getEntryForDate(day))?.weightKg;
      if (now != from) return;
      if (to == null) {
        await database.deleteEntry(day);
      } else {
        await database.upsertEntry(day, to);
      }
    } catch (_) {
      messenger
          .showSnackBar(const SnackBar(content: Text(weightNotChangedText)));
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on TallyValidationException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [useLbsNotifier, decimalSeparatorNotifier]),
      builder: (context, _) => StreamBuilder<List<WeightEntry>>(
        stream: _entries,
        builder: (context, weightSnap) => StreamBuilder<List<TallyCategory>>(
          stream: _categories,
          builder: (context, catSnap) => StreamBuilder<List<TallyEntry>>(
            stream: _tallies,
            builder: (context, tallySnap) => _content(
              context,
              computeTodayTrend(weightSnap.data ?? const [], _today),
              weightSnap.hasData || weightSnap.hasError,
              catSnap.data,
              tallySnap.data ?? const [],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, TodayTrend t, bool weightsLoaded,
      List<TallyCategory>? categories, List<TallyEntry> tallies) {
    final c = TortoColors.of(context);
    final useLbs = useLbsNotifier.value;
    final counts = {for (final e in tallies) e.categoryId: e.count};
    final dayLogged = isDayLogged(tallies, hasWeight: t.todayKg != null);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DayHeader(
              day: stringToDate(_today), beforeDayStart: _beforeDayStart),
          if (_update case final v?) ...[
            const SizedBox(height: 10),
            UpdateBanner(
              version: v,
              onDownload: () => openExternalLink(context, releasesUrl),
              onDismiss: _dismissUpdate,
            ),
          ],
          const SizedBox(height: 10),
          Center(child: _shell(t.trend, useLbs)),
          const SizedBox(height: 12),
          WeightTodayPanel(
            // A new day starts without anything left over from the last one.
            key: ValueKey(_today),
            kg: t.todayKg,
            loaded: weightsLoaded,
            useLbs: useLbs,
            separator: decimalSeparatorNotifier.value,
            onEdit: (area) => _editWeight(t, area),
            onSave: _stepWeight,
          ),
          // Mockup: 12 px gap + 2 px margin above a 24 px header line. The
          // header row is 48 px (tap target of the link), so the visible
          // text sits exactly where a 24 px row with 12 px gaps would be.
          const SizedBox(height: 2),
          SizedBox(
            height: 48,
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Tally',
                        style: TextStyle(
                            fontFamily: TortoFonts.heading,
                            fontWeight: FontWeight.w700,
                            fontSize: 19,
                            color: c.text)),
                  ),
                ),
                Semantics(
                  link: true,
                  child: InkWell(
                    key: const Key('suggestedLimitsLink'),
                    onTap: _openLimits,
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 48,
                      child: Center(
                        child: Text('Suggested limits',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 24 / 15,
                              color: c.link,
                              decoration: TextDecoration.underline,
                              decorationColor: c.link,
                            )),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_offerNewLimits) ...[
            // 16 px visible gap above: the 48 px header row already leaves
            // 12 px under its 24 px text line, plus 4 px here. 16 px below.
            const SizedBox(height: 4),
            _NewLimitsTodayHint(onTap: _openLimits),
            const SizedBox(height: 16),
          ],
          if (categories != null) ...[
            if (categories.isNotEmpty)
              Container(
                decoration: BoxDecoration(
                    color: c.card, borderRadius: BorderRadius.circular(18)),
                // Right 9 (mockup 10): the + button adds 1 px tap margin.
                padding: const EdgeInsets.fromLTRB(16, 4, 9, 4),
                child: Column(
                  children: [
                    for (final cat in categories)
                      TallyRow(
                        category: cat,
                        count: counts[cat.id] ?? 0,
                        dayLogged: dayLogged,
                        onEdit: () => showCategorySheet(context,
                            database: _db, existing: cat),
                        onAdd: () => _guard(
                            () => _db.incrementTally(_today, cat.id)),
                        onRemove: () => _guard(
                            () => _db.decrementTally(_today, cat.id)),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            _AddCategoryButton(
              recommendFewer: categories.length >=
                  TallyRules.recommendedActiveCategories,
              onTap: () => showCategorySheet(context, database: _db),
            ),
          ],
        ],
      ),
    );
  }

  Widget _shell(WeeklyTrend trend, bool useLbs) {
    final latest = trend.latestKg;
    if (latest == null) {
      return const TurtleShell(
        trendText: '–',
        rateText: 'Enter your weight below',
        semanticLabel: 'No trend weight yet. Enter your weight below.',
      );
    }
    final trendText = formatWeight(latest, useLbs);
    // One sentence for screen readers; the arrow is spoken as a word.
    final spoken = [
      '${trend.caption} $trendText',
      ?switch (trend.direction) {
        TrendDirection.falling => 'falling',
        TrendDirection.flat => 'steady',
        TrendDirection.rising => 'rising',
        null => null,
      },
      ?formatWeeklyTrend(trend, useLbs: useLbs, spoken: true),
    ].join(', ');
    return TurtleShell(
      caption: trend.caption,
      trendText: trendText,
      rateText: formatWeeklyTrend(trend, useLbs: useLbs),
      direction: trend.direction,
      semanticLabel: spoken,
    );
  }
}

/// Bar with "Undo" after a weight was saved or removed.
SnackBar weightUndoBar(String text,
        {required TodayPalette palette, required VoidCallback onUndo}) =>
    SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      backgroundColor: palette.plusButton,
      elevation: 0,
      duration: const Duration(seconds: 6),
      // By default a bar with an action stays until it is swiped away.
      persist: false,
      content: Text(text,
          style: TextStyle(
              fontFamily: TortoFonts.body,
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: palette.onPlusButton)),
      action: SnackBarAction(
        label: 'Undo',
        textColor: TortoColors.dark.tabIndicator,
        onPressed: onUndo,
      ),
    );

/// Date of the logical day above the turtle (E23: the 03:00 rule must be
/// visible). Between 00:00 and 03:00 a small hint says the night still
/// counts as the previous day.
class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.beforeDayStart});

  final DateTime day;
  final bool beforeDayStart;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(shortDayLabel(day),
              key: const Key('todayDate'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w600, color: c.textMuted)),
        ),
        if (beforeDayStart) ...[
          const SizedBox(height: 8),
          Center(
            child: Container(
              key: const Key('afterMidnightHint'),
              decoration: BoxDecoration(
                  color: c.hint, borderRadius: BorderRadius.circular(12)),
              // 8 + 16 + 8 = 32 dp, on the 8-pt grid (design review v0.6.1
              // round 2).
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              // 13 px keeps the hint on one line at 390 px (design review
              // v0.6.1); no moon icon, it would wrap again.
              child: Text(afterMidnightHint(day),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13, height: 16 / 13, color: c.hintOn)),
            ),
          ),
        ],
      ],
    );
  }
}

/// Text of the update banner on Today.
String updateBannerText(SemVer v) => 'tortotrack v$v is available';

/// Small banner on Today when a newer version is on GitHub (E25):
/// "Download" opens the latest GitHub Release in the browser, × hides the banner
/// for this version. Same colours as the new-limits hint.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({
    super.key,
    required this.version,
    required this.onDownload,
    required this.onDismiss,
  });

  final SemVer version;
  final VoidCallback onDownload;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return Container(
      key: const Key('todayUpdateBanner'),
      decoration: BoxDecoration(
          color: c.hint, borderRadius: BorderRadius.circular(14)),
      padding: const EdgeInsets.only(left: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(updateBannerText(version),
                style: TextStyle(
                    fontSize: 15, height: 22 / 15, color: c.hintOn)),
          ),
          Semantics(
            link: true,
            child: InkWell(
              key: const Key('updateDownload'),
              onTap: onDownload,
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 48,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Center(
                    child: Text('Download',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: c.link,
                          decoration: TextDecoration.underline,
                          decorationColor: c.link,
                        )),
                  ),
                ),
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'Dismiss',
            child: InkWell(
              key: const Key('updateDismiss'),
              onTap: onDismiss,
              borderRadius: BorderRadius.circular(24),
              child: SizedBox.square(
                dimension: 48,
                child: Center(
                  child: CustomPaint(
                    size: const Size.square(14),
                    painter: _CrossPainter(c.hintOn),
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

/// "×" of the update banner, drawn (no icon font in goldens).
class _CrossPainter extends CustomPainter {
  const _CrossPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset.zero, Offset(size.width, size.height), p);
    canvas.drawLine(Offset(size.width, 0), Offset(0, size.height), p);
  }

  @override
  bool shouldRepaint(_CrossPainter old) => old.color != color;
}

/// Outlined "Add category" button. With [recommendFewer] a line below
/// recommends keeping it simple; adding more stays possible.
class _AddCategoryButton extends StatelessWidget {
  const _AddCategoryButton({required this.recommendFewer, required this.onTap});

  final bool recommendFewer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: c.outline, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('addCategory'),
            onTap: onTap,
            child: SizedBox(
              height: 48,
              child: Center(
                child: Text('Add category',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: c.text)),
              ),
            ),
          ),
        ),
        if (recommendFewer) ...[
          const SizedBox(height: 8),
          Text(
            'We recommend up to ${TallyRules.recommendedActiveCategories}, '
            'so it stays simple.',
            key: const Key('categoryRecommendation'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: c.textMuted),
          ),
        ],
      ],
    );
  }
}

/// Small, non-blocking hint shown when [shouldOfferNewLimits] says the trend
/// moved 5 kg or more from the weight the limits were based on. Tapping it
/// opens the Suggested limits page; nothing changes until the user presses
/// "Use these limits" there. Colours: [TortoColors.hint] / [TortoColors.hintOn]
/// (Lastenheft row "Hinweis"), the cue uses the link colour.
class _NewLimitsTodayHint extends StatelessWidget {
  const _NewLimitsTodayHint({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return Semantics(
      button: true,
      child: Material(
        color: c.hint,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('todayNewLimitsHint'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Drawn, not an icon font: the app bundles no icon font
                // subset that goldens could render.
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: CustomPaint(
                    size: const Size.square(20),
                    painter: _InfoIconPainter(c.hintOn),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(newLimitsHintText,
                          style: TextStyle(
                              fontSize: 15,
                              height: 22 / 15,
                              color: c.hintOn)),
                      const SizedBox(height: 4),
                      Text('Get new limits',
                          style: TextStyle(
                            fontSize: 15,
                            height: 22 / 15,
                            fontWeight: FontWeight.w600,
                            color: c.link,
                            decoration: TextDecoration.underline,
                            decorationColor: c.link,
                          )),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small "i in a circle" for the hint (20 × 20 px, 1.8 px stroke).
class _InfoIconPainter extends CustomPainter {
  const _InfoIconPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final centre = Offset(r, r);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(centre, r - 1, stroke);
    canvas.drawCircle(Offset(r, r * 0.55), 1.3, Paint()..color = color);
    canvas.drawLine(Offset(r, r * 0.9), Offset(r, r * 1.45), stroke);
  }

  @override
  bool shouldRepaint(_InfoIconPainter old) => old.color != color;
}

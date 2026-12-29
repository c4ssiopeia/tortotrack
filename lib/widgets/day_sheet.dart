// "Day sheet" of the List tab (v0.6.1, decision E22): tapping a day opens a
// bottom sheet with that day's weight and tallies, so a forgotten day can be
// filled in later. Same look as the category sheet (padding, scrim, colours).
//
// Which categories are shown:
// - every ACTIVE category (a forgotten tally can be added for any of them);
//   tapping its name opens the same info/edit view as on Today;
// - an ARCHIVED category only if it has a tally on that day. It stays
//   editable (correcting a wrong count of the past is the point of this
//   sheet), and stays in the sheet while it is open even after "−" brought
//   it to 0, so a mis-tap can be undone. The database allows changes to
//   archived categories only for days before today.
//
// Over-limit colours and goal checks use the number stored for that day if the
// day already has tallies of that category, otherwise the current limit —
// which is exactly the snapshot "+" will store (see AppDatabase._changeTally).
// If "−" removes the last tally a past day had when the sheet opened, its
// number is remembered until the sheet closes, so "+" brings the same rule back.
//
// "Delete" (v0.7, replaces the List's swipe) sits at the top right, beside the
// title, where it is easy to find. It always asks what to delete first.
import 'package:flutter/material.dart';
import '../database/database.dart';
import '../database/weight_entry.dart';
import '../main.dart' show decimalSeparatorNotifier, useLbsNotifier;
import '../src/logical_day.dart';
import '../src/theme.dart';
import 'category_sheet.dart' show sheetPadding, showCategorySheet;
import 'tally_row.dart';
import 'weight_today_card.dart';

/// Whether [day] may be opened/edited when the logical today is [today]:
/// today and every past day, never a future day.
bool canEditDay(DateTime day, DateTime today) {
  final d = DateTime(day.year, day.month, day.day);
  final t = DateTime(today.year, today.month, today.day);
  return !d.isAfter(t);
}

/// Row/title label of a day: "Today · Fri, Dec 25" for the logical today,
/// otherwise "Thu, Dec 24".
String dayLabel(DateTime day, DateTime today) {
  final label = shortDayLabel(day);
  return dateToString(day) == dateToString(today) ? 'Today · $label' : label;
}

/// Title of the sheet: the date ("Thu, Dec 24"), plus the year if it is not
/// this year. "Today" moved to [daySheetSubtitle] (design review v0.6.1).
String daySheetTitle(DateTime day, DateTime today) {
  final label = shortDayLabel(day);
  return day.year == today.year ? label : '$label, ${day.year}';
}

/// Subtitle under the title: says whether this is the logical today or a
/// past day (whose changes also move the weight trend).
String daySheetSubtitle(DateTime day, DateTime today) =>
    dateToString(day) == dateToString(today)
        ? 'Today'
        : 'Past day — changes update the trend';

/// Opens the day sheet for [day]; does nothing for a future day.
/// [today] is the logical today (see lib/src/logical_day.dart).
Future<void> showDaySheet(
  BuildContext context, {
  required AppDatabase database,
  required DateTime day,
  required DateTime today,
}) {
  if (!canEditDay(day, today)) return Future.value();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: TortoColors.of(context).background,
    // Same scrim as the category sheet (mockup rgba(20, 18, 16, 0.55)).
    barrierColor: const Color(0x8C141210),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => DaySheet(database: database, day: day, today: today),
  );
}

/// What the sheet shows, read together from one database state.
class _DayData {
  const _DayData(this.weights, this.categories, this.tallies);
  final List<WeightEntry> weights;
  final List<TallyCategory> categories;
  final List<TallyEntry> tallies;
}

/// Answer of the "Delete" dialog.
enum _DeleteChoice { weight, tallies, both }

/// Sheet content; public so tests and goldens can pump it directly.
class DaySheet extends StatefulWidget {
  const DaySheet({
    super.key,
    required this.database,
    required this.day,
    required this.today,
  });

  final AppDatabase database;

  /// The day being edited (time part ignored).
  final DateTime day;

  /// Logical today; used for the subtitle and the archived rule.
  final DateTime today;

  @override
  State<DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<DaySheet> {
  late final String _date = dateToString(widget.day);
  late final Stream<_DayData> _stream;

  /// Archived categories shown in this sheet (see file comment).
  final Set<int> _keptArchived = {};

  /// Categories with an entry on this day when the sheet opened, and those of
  /// their entries that "−" removed since (see file comment).
  Set<int>? _hadEntry;
  final Map<int, TallyEntry> _removed = {};
  String? _error;

  /// Last weight write, so "Delete" can wait for an edit still being saved.
  Future<void> _weightSave = Future.value();

  /// The "Delete" dialog is being prepared or open (guards double taps).
  bool _asking = false;

  /// A deletion was chosen: from here on nothing may be saved any more. The
  /// weight field saves whenever it loses focus, so without this a focus
  /// change while the sheet closes could bring the deleted weight back.
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    // watchAllEntries() re-emits after every change (weights, tallies and
    // categories share one change signal), so "+"/"−" show up at once.
    _stream = widget.database.watchAllEntries().asyncMap((w) async {
      final categories = await widget.database.getAllCategories();
      final tallies = await widget.database.getTalliesForDate(_date);
      _hadEntry ??= {for (final t in tallies) t.categoryId};
      return _DayData(w, categories, tallies);
    });
  }

  /// [_removed] for a category that had an entry when the sheet opened; any
  /// other one always takes its current number and kind.
  Map<int, TallyEntry>? _removedFor(int categoryId) =>
      _hadEntry!.contains(categoryId) ? _removed : null;

  Future<void> _saveWeight(double kg) {
    if (_deleting) return Future.value();
    return _weightSave = widget.database.upsertEntry(_date, kg);
  }

  /// Archived categories are read-only on the logical today, so "Delete"
  /// keeps their tallies. Decided by the day the sheet was opened on, for the
  /// dialog AND the deletion, even if 03:00 passes in between.
  bool get _keepArchived => _date == dateToString(widget.today);

  /// Whether "Delete" would remove this tally.
  bool _deletable(TallyEntry t, List<TallyCategory> categories) =>
      t.count > 0 &&
      (!_keepArchived ||
          categories.any((c) => c.id == t.categoryId && !c.archived));

  Future<void> _delete() async {
    if (_asking || _deleting) return;
    _asking = true;
    try {
      // Finish a half-typed weight first (as leaving the field always does),
      // so that Cancel loses nothing and the dialog offers what is really
      // stored. The focus change arrives in a microtask, hence the await
      // before looking at [_weightSave].
      FocusScope.of(context).unfocus();
      await Future<void>.value();
      try {
        await _weightSave;
      } catch (_) {
        // The weight card has already reported it.
      }
      final hasWeight = await widget.database.getEntryForDate(_date) != null;
      final categories = await widget.database.getAllCategories();
      final tallies = await widget.database.getTalliesForDate(_date);
      final hasTallies = tallies.any((t) => _deletable(t, categories));
      if (!mounted || (!hasWeight && !hasTallies)) return;

      final choice = await _askWhatToDelete(
        hasWeight: hasWeight,
        hasTallies: hasTallies,
        keepsArchived:
            hasTallies && tallies.any((t) => !_deletable(t, categories)),
      );
      if (choice == null || !mounted) return;
      _deleting = true;
      try {
        await switch (choice) {
          _DeleteChoice.weight => widget.database.deleteEntry(_date),
          _DeleteChoice.tallies => widget.database
              .deleteTalliesForDate(_date, keepArchived: _keepArchived),
          _DeleteChoice.both =>
            widget.database.deleteDay(_date, keepArchived: _keepArchived),
        };
      } catch (_) {
        _deleting = false;
        if (mounted) {
          setState(() => _error = 'Could not delete. Please try again.');
        }
        return;
      }
      // isCurrent: never pop the page below if the sheet is already closing.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    } finally {
      _asking = false;
    }
  }

  /// Names the day and offers only what it has; `null` = cancelled.
  Future<_DeleteChoice?> _askWhatToDelete({
    required bool hasWeight,
    required bool hasTallies,
    required bool keepsArchived,
  }) {
    final options = [
      if (hasWeight && hasTallies) ...[
        (_DeleteChoice.weight, 'Weight only'),
        (_DeleteChoice.both, 'Weight and tallies'),
      ] else if (hasWeight)
        (_DeleteChoice.weight, 'Delete weight')
      else
        (_DeleteChoice.tallies, 'Delete tallies'),
    ];
    return showDialog<_DeleteChoice>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${daySheetTitle(widget.day, widget.today)}?'),
        content: Text([
          'This cannot be undone.',
          if (keepsArchived) 'Tallies of archived categories stay.',
        ].join(' ')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          for (final (choice, text) in options)
            TextButton(
              style: TextButton.styleFrom(
                  foregroundColor: TortoColors.of(ctx).awayFromGoal),
              onPressed: () => Navigator.of(ctx).pop(choice),
              child: Text(text),
            ),
        ],
      ),
    );
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_deleting) return;
    try {
      await action();
      if (_error != null && mounted) setState(() => _error = null);
    } on TallyValidationException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final title = daySheetTitle(widget.day, widget.today);
    return Padding(
      // Keeps the weight field above the on-screen keyboard.
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: sheetPadding,
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          label: title,
          explicitChildNodes: true,
          child: ListenableBuilder(
            listenable:
                Listenable.merge([useLbsNotifier, decimalSeparatorNotifier]),
            builder: (context, _) => StreamBuilder<_DayData>(
              stream: _stream,
              builder: (context, snap) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(title,
                              key: const Key('daySheetTitle'),
                              style: TextStyle(
                                  fontFamily: TortoFonts.heading,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 22,
                                  color: c.text)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _deleteButton(c, title, snap.data),
                    ],
                  ),
                  Text(daySheetSubtitle(widget.day, widget.today),
                      key: const Key('daySheetSubtitle'),
                      style: TextStyle(fontSize: 14, color: c.textMuted)),
                  const SizedBox(height: 16),
                  if (snap.data == null)
                    const SizedBox(
                        height: 160,
                        child: Center(child: CircularProgressIndicator()))
                  else
                    ..._content(context, snap.data!),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Bin icon and "Delete". The room is always reserved: the sheet stands on
  /// the bottom edge, so a button that comes and goes could move "+" and "−"
  /// under the finger. Visibility also blocks taps, focus and screen readers
  /// while hidden.
  Widget _deleteButton(TortoColors c, String title, _DayData? data) {
    return Visibility(
      visible: data != null &&
          (data.weights.any((e) => e.date == _date) ||
              data.tallies.any((t) => _deletable(t, data.categories))),
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: TextButton.icon(
        key: const Key('daySheetDelete'),
        onPressed: _delete,
        style: TextButton.styleFrom(
          foregroundColor: c.awayFromGoal,
          minimumSize: const Size(48, 48),
          // Nothing on the right: the word ends where the cards end.
          padding: const EdgeInsets.only(left: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          // Replaces (not merges) the theme style: name the family.
          textStyle: const TextStyle(
              fontFamily: TortoFonts.body,
              fontSize: 15,
              fontWeight: FontWeight.w600),
        ),
        icon: const Icon(Icons.delete_outline, size: 20),
        label: Text('Delete', semanticsLabel: 'Delete entries of $title'),
      ),
    );
  }

  List<Widget> _content(BuildContext context, _DayData data) {
    final c = TortoColors.of(context);
    final weights = {for (final e in data.weights) e.date: e.weightKg};
    // Start value for −/+ on an empty field: newest weight before the day.
    final earlier = weights.keys.where((d) => d.compareTo(_date) < 0).toList()
      ..sort();
    final byCat = {for (final t in data.tallies) t.categoryId: t};
    final dayLogged =
        isDayLogged(data.tallies, hasWeight: weights.containsKey(_date));
    for (final cat in data.categories) {
      if (cat.archived && (byCat[cat.id]?.count ?? 0) > 0) {
        _keptArchived.add(cat.id);
      }
    }
    // An archived category cannot be tallied on the logical today (the
    // database refuses it), so its row is read-only there.
    final isToday = _date == dateToString(widget.today);
    final shown = [
      for (final cat in data.categories)
        if (!cat.archived || _keptArchived.contains(cat.id)) cat,
    ];

    return [
      WeightTodayCard(
        label: 'Weight',
        fieldKey: const Key('daySheetWeight'),
        inlineErrors: true,
        todayKg: weights[_date],
        fallbackKg: earlier.isEmpty ? null : weights[earlier.last],
        useLbs: useLbsNotifier.value,
        separator: decimalSeparatorNotifier.value,
        onSave: _saveWeight,
      ),
      const SizedBox(height: 16),
      Semantics(
        header: true,
        child: Text('Tally',
            style: TextStyle(
                fontFamily: TortoFonts.heading,
                fontWeight: FontWeight.w700,
                fontSize: 19,
                color: c.text)),
      ),
      const SizedBox(height: 12),
      if (shown.isEmpty)
        Text('No categories yet. Add one on the Today tab.',
            style: TextStyle(fontSize: 15, color: c.textMuted))
      else
        Container(
          decoration: BoxDecoration(
              color: c.card, borderRadius: BorderRadius.circular(18)),
          // Same insets as the Today tally card.
          padding: const EdgeInsets.fromLTRB(16, 4, 9, 4),
          child: Column(
            children: [
              for (final cat in shown)
                TallyRow(
                  // No chevron in the sheet (owner decision E29).
                  showChevron: false,
                  category: _withDayLimit(cat, byCat[cat.id] ?? _removed[cat.id]),
                  count: byCat[cat.id]?.count ?? 0,
                  dayLogged: dayLogged,
                  // Active: the name opens the same info/edit view as on
                  // Today (E24 examples live there). Archived: read-only name.
                  onEdit: cat.archived
                      ? null
                      : () => showCategorySheet(context,
                          database: widget.database, existing: cat),
                  onAdd: cat.archived && isToday
                      ? null
                      : () => _guard(() => widget.database.incrementTally(
                          _date, cat.id,
                          removed: _removedFor(cat.id))),
                  onRemove: cat.archived && isToday
                      ? null
                      : () => _guard(() => widget.database.decrementTally(
                          _date, cat.id,
                          removed: _removedFor(cat.id))),
                ),
            ],
          ),
        ),
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(_error!,
            key: const Key('daySheetError'),
            style: TextStyle(fontSize: 13, color: c.awayFromGoal)),
      ],
      const SizedBox(height: 16),
      _DoneButton(onTap: () => Navigator.of(context).maybePop()),
    ];
  }

  /// [cat] with the limit or goal that applies to this day (see file comment).
  static TallyCategory _withDayLimit(TallyCategory cat, TallyEntry? entry) =>
      entry == null
          ? cat
          : TallyCategory(
              id: cat.id,
              name: cat.name,
              unit: cat.unit,
              dailyLimit: entry.limitAtDay,
              kind: entry.kindAtDay,
              sortOrder: cat.sortOrder,
              archived: cat.archived,
              note: cat.note,
              presetKey: cat.presetKey,
            );
}

/// Outlined "Done" button (same style as Today's "Add category"). Changes
/// are already saved; it only closes the sheet.
class _DoneButton extends StatelessWidget {
  const _DoneButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.outline, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('daySheetDone'),
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            child: Text('Done',
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600, color: c.text)),
          ),
        ),
      ),
    );
  }
}

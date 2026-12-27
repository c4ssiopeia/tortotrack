// Plain data classes for the tally feature (database version 3).
//
// A "tally" is one portion of a calorie-dense food group (e.g. 1 tbsp oil).
// Categories define what is counted and the daily limit or goal; tally entries
// hold the count per day and category.

/// What the daily number of a category means.
enum TallyKind {
  /// At most this many a day.
  limit,

  /// At least this many a day.
  goal,

  /// No number at all ("Just count"); stored as "the number is NULL".
  count;

  /// The kind for a stored `kind` column [raw] and its number. Anything
  /// unknown reads as a limit, so odd data can never crash the app.
  static TallyKind fromDb(Object? raw, int? number) =>
      number == null ? count : (raw == goal.name ? goal : limit);

  /// Value of the `kind` column, which knows only 'limit' and 'goal'.
  String get dbValue => this == goal ? goal.name : limit.name;
}

/// True when [count] is above a daily [limit]. Goals and "just count" are
/// never over.
bool isOverLimit(int count, int? limit, {TallyKind kind = TallyKind.limit}) =>
    kind == TallyKind.limit && limit != null && count > limit;

/// True when [count] keeps a daily [limit]; 0 is as good as using it up.
/// Only meaningful on a logged day (see [isDayLogged]). Goals and "just count"
/// have no limit to keep.
bool isWithinLimit(int count, int? limit, TallyKind kind) =>
    kind == TallyKind.limit && limit != null && count <= limit;

/// True when [count] has reached the daily [number] of a goal.
bool isGoalReached(int count, int? number, TallyKind kind) =>
    kind == TallyKind.goal && number != null && count >= number;

/// True when [count] is still below the daily [number] of a goal. Like
/// [isWithinLimit] only meaningful on a logged day.
bool isBelowGoal(int count, int? number, TallyKind kind) =>
    kind == TallyKind.goal && number != null && count < number;

/// One row of the `categories` table.
class TallyCategory {
  final int id;
  final String name;

  /// Portion size shown next to the count, e.g. "1 tbsp". May be empty.
  final String unit;

  /// Tallies per day: at most (limit, 0–20) or at least (goal, 1–20), see
  /// [kind]. `null` means "just count".
  final int? dailyLimit;

  /// Always matches [dailyLimit]: [TallyKind.count] exactly when it is `null`.
  final TallyKind kind;
  final int sortOrder;

  /// Archived categories are hidden from Today but keep their old tallies.
  final bool archived;

  /// Optional free-text info for custom categories (shown by the UI).
  final String? note;

  /// Identifies built-in / suggested categories even after a rename
  /// (see `TallyPresetKey`). `null` for fully custom categories.
  final String? presetKey;

  const TallyCategory({
    required this.id,
    required this.name,
    required this.unit,
    required this.dailyLimit,
    required this.sortOrder,
    required this.archived,
    this.note,
    this.presetKey,
    TallyKind kind = TallyKind.limit,
  }) : kind = dailyLimit == null
            ? TallyKind.count
            : (kind == TallyKind.goal ? TallyKind.goal : TallyKind.limit);

  bool get justCount => dailyLimit == null;

  factory TallyCategory.fromRow(Map<String, Object?> row) => TallyCategory(
        id: row['id'] as int,
        name: row['name'] as String,
        unit: (row['unit'] as String?) ?? '',
        dailyLimit: row['daily_limit'] as int?,
        sortOrder: row['sort_order'] as int,
        archived: (row['archived'] as int) != 0,
        note: row['note'] as String?,
        presetKey: row['preset_key'] as String?,
        kind: TallyKind.fromDb(row['kind'], row['daily_limit'] as int?),
      );
}

/// One row of the `tally_entries` table.
class TallyEntry {
  final String date; // YYYY-MM-DD
  final int categoryId;
  final int count;

  /// Snapshot of the category limit on that day, so that later limit changes
  /// do not rewrite history. `null` = the category was "just count".
  final int? limitAtDay;

  /// Snapshot of what [limitAtDay] meant on that day (limit or goal).
  final TallyKind kindAtDay;

  const TallyEntry({
    required this.date,
    required this.categoryId,
    required this.count,
    required this.limitAtDay,
    TallyKind kindAtDay = TallyKind.limit,
  }) : kindAtDay = limitAtDay == null
            ? TallyKind.count
            : (kindAtDay == TallyKind.goal ? TallyKind.goal : TallyKind.limit);

  bool get overLimit => isOverLimit(count, limitAtDay, kind: kindAtDay);

  /// The category was a goal that day and the count did not reach it.
  bool get missedGoal => isBelowGoal(count, limitAtDay, kindAtDay);

  factory TallyEntry.fromRow(Map<String, Object?> row) => TallyEntry(
        date: row['date'] as String,
        categoryId: row['category_id'] as int,
        count: row['count'] as int,
        limitAtDay: row['limit_at_day'] as int?,
        kindAtDay:
            TallyKind.fromDb(row['kind_at_day'], row['limit_at_day'] as int?),
      );
}

/// Result of [AppDatabase.daysWithinLimit] ("on target" days).
class DaysWithinLimit {
  /// Logged days (weight entry or any tally) with no category above its limit
  /// and every goal reached.
  final int withinLimit;

  /// Days with a weight entry or at least one tally (within limit or not).
  final int loggedDays;

  /// Length of the window that was looked at.
  final int totalDays;

  const DaysWithinLimit({
    required this.withinLimit,
    required this.loggedDays,
    required this.totalDays,
  });
}

/// Whether one day counts as "within limit", shown as "on target" (E11).
///
/// A day is "logged" if it has a weight entry ([hasWeight]) or any tally.
/// Unlogged days never count — an empty day could mean "forgot to log" just
/// as well as "ate none", so the app does not reward it. On a logged day a
/// category without a row has count 0 and is therefore within its limit;
/// the day counts if no tally row exceeds its `limit_at_day` (v0.7: or misses
/// its goal).
///
/// 0 tallies do not reach a goal. Such a day has no row and therefore no
/// snapshot, so [goalCategoryIds] names the categories that are goals NOW:
/// without a tally that day they were not reached.
bool isDayWithinLimit(Iterable<TallyEntry> entriesOfDay,
    {bool hasWeight = false, Set<int> goalCategoryIds = const {}}) {
  if (!isDayLogged(entriesOfDay, hasWeight: hasWeight)) return false;
  final counted = entriesOfDay.where((e) => e.count > 0);
  final withTally = {for (final e in counted) e.categoryId};
  return counted.every((e) => !e.overLimit && !e.missedGoal) &&
      withTally.containsAll(goalCategoryIds);
}

/// Whether anything was logged on a day (decision E11): a weight entry
/// ([hasWeight]) or at least one tally with count > 0. Rows with count 0
/// (e.g. after "−") do not make a day logged.
bool isDayLogged(Iterable<TallyEntry> entriesOfDay,
        {required bool hasWeight}) =>
    hasWeight || entriesOfDay.any((e) => e.count > 0);

/// Thrown when category input or a tally operation is invalid. [message] is a
/// short English text the UI may show directly.
class TallyValidationException implements Exception {
  final String message;
  const TallyValidationException(this.message);
  @override
  String toString() => 'TallyValidationException: $message';
}

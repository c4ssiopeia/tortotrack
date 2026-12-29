import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../src/csv_io.dart' show minImportWeightKg, maxImportWeightKg;
import '../src/demo_data.dart';
import '../src/energy_prefs.dart';
import '../src/limits.dart';
import '../src/logical_day.dart';
import '../src/tally_csv.dart';
import '../src/tally_presets.dart';
import 'schema.dart';
import 'tally_models.dart';
import 'weight_entry.dart';

export 'tally_models.dart';

/// Opens the database; injectable so tests can use an FFI in-memory DB.
typedef DatabaseOpener = Future<Database> Function();

// Manages the SQLite database via sqflite (uses Android's built-in SQLite —
// no native library bundling required, no JNI issues at startup).
//
// All SQL is parametrised (whereArgs / insert maps) — never string-built
// from user input.
class AppDatabase {
  AppDatabase({DatabaseOpener? opener, DateTime Function()? clock})
      : _opener = opener ?? _openDefault,
        _clock = clock ?? DateTime.now;

  final DatabaseOpener _opener;

  /// "Now" source; decides which day counts as today for limit snapshots.
  final DateTime Function() _clock;
  Future<Database>? _instance;

  // Broadcast stream controller: any mutation calls _notify() so that all
  // active watch() streams re-query and emit fresh data.
  final _changes = StreamController<void>.broadcast();

  Future<Database> get _db => _instance ??= _opener();

  static Future<Database> _openDefault() async {
    // On Android/iOS, sqflite's getDatabasesPath() is the standard location.
    // On desktop (Linux/Windows/macOS) we use getApplicationSupportDirectory()
    // because getDatabasesPath() returns an unstable path when running via FFI.
    const name = seedDemoData ? demoDatabaseName : 'tortotrack.db';
    final String dbPath;
    if (Platform.isAndroid || Platform.isIOS) {
      dbPath = p.join(await getDatabasesPath(), name);
    } else {
      final dir = await getApplicationSupportDirectory();
      await Directory(dir.path).create(recursive: true);
      dbPath = p.join(dir.path, name);
    }
    return openAppDatabase(databaseFactory, dbPath);
  }

  /// Closes the database (tests).
  Future<void> close() async {
    final instance = _instance;
    _instance = null;
    if (instance != null) await (await instance).close();
  }

  void _notify() => _changes.add(null);

  // Logical day (starts at 03:00, see lib/src/logical_day.dart).
  String get _today => logicalTodayString(_clock());

  // ---------------------------------------------------------------------
  // Weights
  // ---------------------------------------------------------------------

  static WeightEntry _row(Map<String, Object?> row) => WeightEntry(
        date: row['date'] as String,
        weightKg: (row['weight_kg'] as num).toDouble(),
      );

  // All entries ever recorded, sorted by date ascending.
  Future<List<WeightEntry>> getAllEntries() async {
    final rows = await (await _db).query('weight_entries', orderBy: 'date ASC');
    return rows.map(_row).toList();
  }

  // All entries for a given month, sorted by date ascending.
  Future<List<WeightEntry>> getEntriesForMonth(int year, int month) async {
    final prefix =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
    final rows = await (await _db).query(
      'weight_entries',
      where: 'date LIKE ?',
      whereArgs: ['$prefix%'],
      orderBy: 'date ASC',
    );
    return rows.map(_row).toList();
  }

  // Single entry for a specific date, or null if none exists.
  Future<WeightEntry?> getEntryForDate(String date) async {
    final rows = await (await _db).query(
      'weight_entries',
      where: 'date = ?',
      whereArgs: [date],
    );
    return rows.isEmpty ? null : _row(rows.first);
  }

  // Insert a new entry or replace the weight if the date already exists.
  // Validated by [_checkEntry] (last line of defence behind the UI checks).
  Future<void> upsertEntry(String date, double weightKg) async {
    _checkEntry(date, weightKg);
    await (await _db).insert(
      'weight_entries',
      {'date': date, 'weight_kg': weightKg},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _notify();
  }

  /// Inserts or replaces many entries at once (CSV import): one transaction
  /// with one batch, so a 10 000-row import is fast, all-or-nothing, and
  /// watchers re-query only once. Every entry is validated BEFORE anything
  /// is written; one bad entry throws [ArgumentError] and nothing is stored.
  /// Returns the number of entries written.
  Future<int> upsertEntries(List<WeightEntry> entries) async {
    for (final e in entries) {
      _checkEntry(e.date, e.weightKg);
    }
    if (entries.isEmpty) return 0;
    await (await _db).transaction((txn) async {
      final batch = txn.batch();
      for (final e in entries) {
        batch.insert(
          'weight_entries',
          {'date': e.date, 'weight_kg': e.weightKg},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
    _notify();
    return entries.length;
  }

  // Only a real YYYY-MM-DD date and a finite weight in the app-wide
  // plausible range ([minImportWeightKg]–[maxImportWeightKg]) reach the
  // database, so the CSV exports can only ever contain dates and numbers.
  static void _checkEntry(String date, double weightKg) {
    if (!isValidIsoDate(date)) {
      throw ArgumentError.value(date, 'date', 'not a YYYY-MM-DD date');
    }
    if (!weightKg.isFinite ||
        weightKg < minImportWeightKg - 1e-9 ||
        weightKg > maxImportWeightKg + 1e-9) {
      throw ArgumentError.value(weightKg, 'weightKg', 'outside 20–500 kg');
    }
  }

  // Permanently delete the weight of a specific date (its tallies stay).
  Future<void> deleteEntry(String date) async {
    await (await _db)
        .delete('weight_entries', where: 'date = ?', whereArgs: [date]);
    _notify();
  }

  /// Permanently deletes a whole day: its weight and its tallies, in one
  /// transaction (both or nothing) with one change signal. [keepArchived]: see
  /// [_deleteTallies].
  Future<void> deleteDay(String date, {required bool keepArchived}) async {
    await (await _db).transaction((txn) async {
      await txn.delete('weight_entries', where: 'date = ?', whereArgs: [date]);
      await _deleteTallies(txn, date, keepArchived);
    });
    _notify();
  }

  /// Permanently deletes the tallies of one day; its weight stays.
  /// [keepArchived]: see [_deleteTallies].
  Future<void> deleteTalliesForDate(String date,
      {required bool keepArchived}) async {
    await _deleteTallies(await _db, date, keepArchived);
    _notify();
  }

  // Tallies of archived categories are read-only on the logical today, so
  // deleting today keeps them. The caller says whether that applies and not
  // the clock here: the day can end at 03:00 while the user is being asked,
  // and what the dialog said must be what happens.
  Future<void> _deleteTallies(
      DatabaseExecutor ex, String date, bool keepArchived) {
    return ex.delete(
      'tally_entries',
      where: keepArchived
          ? 'date = ? AND category_id IN '
              '(SELECT id FROM categories WHERE archived = 0)'
          : 'date = ?',
      whereArgs: [date],
    );
  }

  // Permanently delete every weight entry (weights only). For the full
  // "Delete all data" use [deleteAllData].
  Future<void> deleteAllEntries() async {
    await (await _db).delete('weight_entries');
    _notify();
  }

  /// "Delete all data": weights, tallies and categories (the three default
  /// categories are re-seeded), plus the energy inputs via [wipePrefs]
  /// (default [EnergyPrefs.clear]; tests may pass a stub).
  Future<void> deleteAllData({
    Future<void> Function() wipePrefs = EnergyPrefs.clear,
  }) async {
    await (await _db).transaction((txn) async {
      await txn.delete('tally_entries');
      await txn.delete('categories');
      await txn.delete('weight_entries');
      await seedDefaultCategories(txn);
    });
    await wipePrefs();
    _notify();
  }

  // Live stream of all entries — emits immediately, then again on every change.
  Stream<List<WeightEntry>> watchAllEntries() => _watch(getAllEntries);

  // Live stream of entries for a given month — same pattern as watchAllEntries.
  Stream<List<WeightEntry>> watchEntriesForMonth(int year, int month) =>
      _watch(() => getEntriesForMonth(year, month));

  Stream<T> _watch<T>(Future<T> Function() query) async* {
    yield await query();
    await for (final _ in _changes.stream) {
      yield await query();
    }
  }

  // Fills the database with the invented days of [demoDays], only if there are
  // no weights yet. Called at app start only when asked for (see seedDemoData
  // in lib/src/demo_data.dart).
  Future<void> seedDummyData() async {
    if ((await getAllEntries()).isNotEmpty) return;
    for (final c in demoCategories) {
      await addCategory(
          name: c.name,
          unit: c.unit,
          dailyLimit: c.number,
          kind: c.goal ? TallyKind.goal : TallyKind.limit);
    }
    final categories = await getActiveCategories();
    final today = logicalToday(_clock());
    await (await _db).transaction((txn) async {
      final batch = txn.batch();
      for (final day in demoDays()) {
        final date = dateToString(
            DateTime(today.year, today.month, today.day - day.daysAgo));
        if (day.weightKg case final kg?) {
          batch.insert('weight_entries', {'date': date, 'weight_kg': kg});
        }
        for (final (i, count) in day.tallies.indexed) {
          if (count == 0 || i >= categories.length) continue;
          batch.insert(
              'tally_entries',
              {
                'date': date,
                'category_id': categories[i].id,
                'count': count,
                'limit_at_day': categories[i].dailyLimit,
                'kind_at_day': categories[i].kind.dbValue,
              },
              conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
      await batch.commit(noResult: true);
    });
    _notify();
  }

  // ---------------------------------------------------------------------
  // Categories
  // ---------------------------------------------------------------------

  /// Active (not archived) categories in display order.
  Future<List<TallyCategory>> getActiveCategories() async {
    final rows = await (await _db).query('categories',
        where: 'archived = 0', orderBy: 'sort_order ASC, id ASC');
    return rows.map(TallyCategory.fromRow).toList();
  }

  /// All categories including archived ones (for List / export).
  Future<List<TallyCategory>> getAllCategories() async {
    final rows = await (await _db)
        .query('categories', orderBy: 'sort_order ASC, id ASC');
    return rows.map(TallyCategory.fromRow).toList();
  }

  Future<TallyCategory?> getCategory(int id) async =>
      _category(await _db, id);

  static Future<TallyCategory?> _category(DatabaseExecutor ex, int id) async {
    final rows =
        await ex.query('categories', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : TallyCategory.fromRow(rows.first);
  }

  Stream<List<TallyCategory>> watchActiveCategories() =>
      _watch(getActiveCategories);

  /// Adds a category; returns its id. Throws [TallyValidationException] on
  /// invalid input. [kind] says whether [dailyLimit] is a limit or a goal;
  /// `null` as [dailyLimit] is "just count" whatever [kind] says.
  Future<int> addCategory({
    required String name,
    String unit = '',
    required int? dailyLimit,
    TallyKind kind = TallyKind.limit,
    String? note,
    String? presetKey,
  }) async {
    final v = _validate(name, unit, dailyLimit, kind, note);
    final id = await (await _db).transaction((txn) async {
      final maxOrder = (await txn.rawQuery(
              'SELECT COALESCE(MAX(sort_order), -1) AS m FROM categories'))
          .first['m'] as int;
      return txn.insert('categories', {
        'name': v.name,
        'unit': v.unit,
        'daily_limit': dailyLimit,
        'kind': v.kind.dbValue,
        'sort_order': maxOrder + 1,
        'archived': 0,
        'note': v.note,
        'preset_key': presetKey,
      });
    });
    _notify();
    return id;
  }

  /// Replaces name, unit, limit or goal, and note of a category. A new one also
  /// updates today's snapshot so Today shows the right colour at once;
  /// past days keep their old `limit_at_day` and `kind_at_day`.
  Future<void> updateCategory(
    int id, {
    required String name,
    String unit = '',
    required int? dailyLimit,
    TallyKind kind = TallyKind.limit,
    String? note,
  }) async {
    final v = _validate(name, unit, dailyLimit, kind, note);
    await (await _db).transaction((txn) async {
      final n = await txn.update(
        'categories',
        {
          'name': v.name,
          'unit': v.unit,
          'daily_limit': dailyLimit,
          'kind': v.kind.dbValue,
          'note': v.note,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      if (n == 0) throw const TallyValidationException('Category not found.');
      await _refreshTodaySnapshot(txn, id, dailyLimit, v.kind);
    });
    _notify();
  }

  /// Hides the category from Today. Its tallies stay in the database.
  Future<void> archiveCategory(int id) => _setArchived(id, true);

  /// Brings an archived category back.
  Future<void> unarchiveCategory(int id) => _setArchived(id, false);

  Future<void> _setArchived(int id, bool archived) async {
    await (await _db).transaction((txn) async {
      final cat = await _category(txn, id);
      if (cat == null) {
        throw const TallyValidationException('Category not found.');
      }
      if (cat.archived == archived) return;
      await txn.update('categories', {'archived': archived ? 1 : 0},
          where: 'id = ?', whereArgs: [id]);
    });
    _notify();
  }

  /// Applies "Use these limits" to the three fixed categories (found by
  /// preset key, so renamed ones are still updated). Sets the number AND
  /// whether it is a limit or a goal, also for one that was "just count".
  /// Archived categories are skipped: number, kind and today's snapshot stay.
  Future<void> applySuggestedLimits(SuggestedLimits s) async {
    final fats = s.oilAndNutsAreGoals ? TallyKind.goal : TallyKind.limit;
    final byKey = {
      TallyPresetKey.oil: (s.oilTallies, fats),
      TallyPresetKey.nuts: (s.nutsTallies, fats),
      TallyPresetKey.snacks: (s.snackTallies, TallyKind.limit),
    };
    await (await _db).transaction((txn) async {
      for (final MapEntry(key: key, value: (limit, kind)) in byKey.entries) {
        final rows = await txn.query('categories',
            columns: ['id'],
            where: 'preset_key = ? AND archived = 0',
            whereArgs: [key]);
        for (final r in rows) {
          final id = r['id'] as int;
          await txn.update(
              'categories', {'daily_limit': limit, 'kind': kind.dbValue},
              where: 'id = ?', whereArgs: [id]);
          await _refreshTodaySnapshot(txn, id, limit, kind);
        }
      }
    });
    _notify();
  }

  Future<void> _refreshTodaySnapshot(
      DatabaseExecutor ex, int categoryId, int? limit, TallyKind kind) {
    return ex.update(
        'tally_entries', {'limit_at_day': limit, 'kind_at_day': kind.dbValue},
        where: 'category_id = ? AND date = ?',
        whereArgs: [categoryId, _today]);
  }

  static ({String name, String unit, String? note, TallyKind kind}) _validate(
      String name, String unit, int? dailyLimit, TallyKind kind, String? note) {
    final n = name.trim();
    final u = unit.trim();
    final t = note?.trim();
    if (n.isEmpty) throw const TallyValidationException('Name is required.');
    if (n.runes.length > TallyRules.maxNameLength) {
      throw const TallyValidationException(
          'Name: at most ${TallyRules.maxNameLength} characters.');
    }
    if (u.runes.length > TallyRules.maxUnitLength) {
      throw const TallyValidationException(
          'Unit: at most ${TallyRules.maxUnitLength} characters.');
    }
    if (t != null && t.runes.length > TallyRules.maxNoteLength) {
      throw const TallyValidationException(
          'Info: at most ${TallyRules.maxNoteLength} characters.');
    }
    // Control characters would break CSV rows and layouts.
    final control = RegExp(r'[\x00-\x1F\x7F]');
    if (control.hasMatch(n) || control.hasMatch(u)) {
      throw const TallyValidationException('Invalid characters.');
    }
    if (t != null && RegExp(r'[\x00-\x09\x0B-\x1F\x7F]').hasMatch(t)) {
      throw const TallyValidationException('Invalid characters.');
    }
    final goal = kind == TallyKind.goal;
    final min = goal ? TallyRules.minGoal : TallyRules.minLimit;
    if (dailyLimit != null &&
        (dailyLimit < min || dailyLimit > TallyRules.maxLimit)) {
      throw TallyValidationException('${goal ? 'Goal' : 'Limit'} must be '
          '$min–${TallyRules.maxLimit}.');
    }
    return (
      name: n,
      unit: u,
      note: (t == null || t.isEmpty) ? null : t,
      // "Just count" has no kind of its own in the database.
      kind: dailyLimit == null ? TallyKind.count : kind,
    );
  }

  // ---------------------------------------------------------------------
  // Tallies
  // ---------------------------------------------------------------------

  /// Adds one tally; returns the new count. [removed]: see [_changeTally].
  Future<int> incrementTally(String date, int categoryId,
          {Map<int, TallyEntry>? removed}) =>
      _changeTally(date, categoryId, 1, removed);

  /// Removes one tally (never below 0); returns the new count. [removed]: see
  /// [_changeTally].
  Future<int> decrementTally(String date, int categoryId,
          {Map<int, TallyEntry>? removed}) =>
      _changeTally(date, categoryId, -1, removed);

  // Rows with count 0 are deleted, so "has a row" == "has a tally" and the
  // CSV export has no empty rows. A new row snapshots the category's CURRENT
  // limit and kind — also for a past day, since those of back then are unknown
  // (v0.6.1: tallies added later for a past day therefore use today's limit).
  // An existing row's snapshot is refreshed only for today (editing an old
  // day must not rewrite the limit already stored for it).
  //
  // [removed] (by category id) is the caller's memory for ONE date: "−" to 0 on
  // a past day puts the deleted row there, and the next "+" takes limit and
  // kind from it instead of the category. Read and written inside the
  // transaction, because fast taps queue up here before any UI rebuild. Today's
  // rows are never remembered: they follow the category, also when the "+"
  // comes after 03:00.
  Future<int> _changeTally(String date, int categoryId, int delta,
      Map<int, TallyEntry>? removed) async {
    if (!isValidIsoDate(date)) {
      throw TallyValidationException('Invalid date: $date');
    }
    final result = await (await _db).transaction((txn) async {
      final cat = await _category(txn, categoryId);
      if (cat == null) {
        throw const TallyValidationException('Category not found.');
      }
      // Archived categories take no new tallies today (or later), but a
      // past day may still be corrected (v0.6.1 day sheet in the List:
      // it shows an archived category for a day that has its tallies).
      if (cat.archived && date.compareTo(_today) >= 0) {
        throw const TallyValidationException('Category is archived.');
      }
      final rows = await txn.query('tally_entries',
          where: 'date = ? AND category_id = ?',
          whereArgs: [date, categoryId]);
      final existing = rows.isEmpty ? null : TallyEntry.fromRow(rows.first);
      final current = existing?.count ?? 0;
      // A count above the maximum (older versions allowed 99) is kept: "+"
      // does nothing then, "−" lowers it by one.
      final next = (current + delta)
          .clamp(0, math.max(current, TallyRules.maxCountPerDay))
          .toInt();
      if (next == current) return current;
      final isToday = date == _today;
      if (next == 0) {
        await txn.delete('tally_entries',
            where: 'date = ? AND category_id = ?',
            whereArgs: [date, categoryId]);
        if (!isToday) removed?[categoryId] = existing!;
        return 0;
      }
      final rule = isToday ? null : existing ?? removed?[categoryId];
      final (limit, kind) = rule == null
          ? (cat.dailyLimit, cat.kind)
          : (rule.limitAtDay, rule.kindAtDay);
      await txn.insert(
        'tally_entries',
        {
          'date': date,
          'category_id': categoryId,
          'count': next,
          'limit_at_day': limit,
          'kind_at_day': kind.dbValue,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return next;
    });
    _notify();
    return result;
  }

  /// Tally entries of one day (only categories with count > 0).
  Future<List<TallyEntry>> getTalliesForDate(String date) async {
    final rows = await (await _db).query('tally_entries',
        where: 'date = ?', whereArgs: [date], orderBy: 'category_id ASC');
    return rows.map(TallyEntry.fromRow).toList();
  }

  Stream<List<TallyEntry>> watchTalliesForDate(String date) =>
      _watch(() => getTalliesForDate(date));

  /// Tally entries from [from] to [to] inclusive (YYYY-MM-DD), by date.
  Future<List<TallyEntry>> getTalliesInRange(String from, String to) async {
    final rows = await (await _db).query('tally_entries',
        where: 'date >= ? AND date <= ?',
        whereArgs: [from, to],
        orderBy: 'date ASC, category_id ASC');
    return rows.map(TallyEntry.fromRow).toList();
  }

  /// Days on target (limits kept, goals reached) in the last [days] days
  /// ending at [endDate]
  /// (default today). A day is logged if it has a weight entry or a tally;
  /// unlogged days never count (see [isDayWithinLimit], decision E11).
  Future<DaysWithinLimit> daysWithinLimit({int days = 7, String? endDate}) async {
    final end = endDate ?? _today;
    if (!isValidIsoDate(end) || days < 1) {
      throw ArgumentError('Invalid window: $end / $days');
    }
    final endDt = stringToDate(end);
    // Calendar-day arithmetic via DateTime(y, m, d - n) is DST-safe.
    final startDt = DateTime(endDt.year, endDt.month, endDt.day - (days - 1));
    final entries = await getTalliesInRange(dateToString(startDt), end);
    final weightRows = await (await _db).query('weight_entries',
        columns: ['date'],
        where: 'date >= ? AND date <= ?',
        whereArgs: [dateToString(startDt), end]);
    final weightDays = {for (final r in weightRows) r['date'] as String};
    final goalIds = {
      for (final c in await getActiveCategories())
        if (c.kind == TallyKind.goal) c.id,
    };
    final byDay = <String, List<TallyEntry>>{
      for (final d in weightDays) d: <TallyEntry>[],
    };
    for (final e in entries) {
      byDay.putIfAbsent(e.date, () => []).add(e);
    }
    final within = byDay.entries
        .where((d) =>
            isDayWithinLimit(d.value,
                hasWeight: weightDays.contains(d.key),
                goalCategoryIds: goalIds))
        .length;
    return DaysWithinLimit(
        withinLimit: within, loggedDays: byDay.length, totalDays: days);
  }

  /// Rows for the tally CSV export (all categories, archived included).
  Future<List<TallyCsvRow>> getTallyCsvRows() async {
    final rows = await (await _db).rawQuery('''
      SELECT t.date, c.name, c.unit, t.limit_at_day, t.kind_at_day, t.count
      FROM tally_entries t JOIN categories c ON c.id = t.category_id
      ORDER BY t.date ASC, c.sort_order ASC, c.id ASC
    ''');
    return rows
        .map((r) => TallyCsvRow(
              date: r['date'] as String,
              category: r['name'] as String,
              unit: (r['unit'] as String?) ?? '',
              limit: r['limit_at_day'] as int?,
              count: r['count'] as int,
              kind: TallyKind.fromDb(
                  r['kind_at_day'], r['limit_at_day'] as int?),
            ))
        .toList();
  }
}

// Single shared instance for the whole app.
final db = AppDatabase();

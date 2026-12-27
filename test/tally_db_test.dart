import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/database/schema.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/src/csv_io.dart';
import 'package:tortotrack/src/energy_prefs.dart';
import 'package:tortotrack/src/limits.dart';
import 'package:tortotrack/src/tally_presets.dart';

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;
  late Directory tmp;
  late String path;
  late AppDatabase repo;
  // Fixed "today" so limit snapshots and day windows are deterministic.
  const today = '2026-03-10';

  AppDatabase open() => AppDatabase(
        opener: () => openAppDatabase(factory, path),
        clock: () => DateTime(2026, 3, 10, 12),
      );

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('tortotrack_test');
    path = p.join(tmp.path, 'test.db');
    repo = open();
  });

  tearDown(() async {
    await repo.close();
    await tmp.delete(recursive: true);
  });

  group('migration v1 → v2', () {
    test('keeps weights and seeds categories', () async {
      // Build a real v1 database exactly as v0.5.4 created it.
      final v1 = await factory.openDatabase(path,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (db, _) => db.execute('''
              CREATE TABLE weight_entries (
                date      TEXT PRIMARY KEY,
                weight_kg REAL NOT NULL
              )
            '''),
          ));
      await v1.insert('weight_entries', {'date': '2026-01-01', 'weight_kg': 80.4});
      await v1.insert('weight_entries', {'date': '2026-01-02', 'weight_kg': 79.95});
      await v1.close();

      final weights = await repo.getAllEntries();
      expect(weights.map((e) => (e.date, e.weightKg)),
          [('2026-01-01', 80.4), ('2026-01-02', 79.95)]);

      final cats = await repo.getActiveCategories();
      expect(cats.map((c) => (c.name, c.unit, c.dailyLimit, c.presetKey)), [
        ('Oil and spreads', '1 tbsp', 3, TallyPresetKey.oil),
        ('Nuts and nut butter', '25 g', 1, TallyPresetKey.nuts),
        ('Sweets and snacks', '150 kcal', 1, TallyPresetKey.snacks),
      ]);
      await repo.close();
      final raw = await factory.openDatabase(path);
      expect(await raw.getVersion(), kDbVersion);
      await raw.close();
    });

    test('fresh install creates all tables and seeds once', () async {
      expect((await repo.getAllCategories()).length, 3);
      await repo.close();
      repo = open(); // re-open must not seed again
      expect((await repo.getAllCategories()).length, 3);
      expect(await repo.getAllEntries(), isEmpty);
    });
  });

  group('categories', () {
    test('add validates name, unit, limit', () async {
      Future<int> add(String n, {String u = '', int? l = 1}) =>
          repo.addCategory(name: n, unit: u, dailyLimit: l);
      final invalid = throwsA(isA<TallyValidationException>());
      await expectLater(add('   '), invalid);
      await expectLater(add('x' * 25), invalid);
      await expectLater(add('ok', u: 'u' * 13), invalid);
      await expectLater(add('ok', l: 21), invalid);
      await expectLater(add('ok', l: -1), invalid);
      await expectLater(add('bad\nname'), invalid);
      // Boundaries are accepted; name is trimmed; 24 unicode chars are ok.
      final id = await add('  ${'ä' * 24}  ', u: 'u' * 12, l: 20);
      final c = (await repo.getCategory(id))!;
      expect(c.name, 'ä' * 24);
      expect(c.dailyLimit, 20);
      final idCount = await add('Coffee', l: null);
      expect((await repo.getCategory(idCount))!.justCount, isTrue);
    });

    test('more than 5 can be active, also after unarchiving', () async {
      final ids = [
        for (var i = 0; i < 9; i++)
          await repo.addCategory(name: 'C$i', dailyLimit: 0),
      ];
      expect(await repo.getActiveCategories(), hasLength(12));
      await repo.archiveCategory(ids.first);
      await repo.unarchiveCategory(ids.first);
      expect(await repo.getActiveCategories(), hasLength(12));
    });

    test('goal: 1–20, limit: 0–20, just count has no kind', () async {
      Future<int> add(int? n, TallyKind k) =>
          repo.addCategory(name: 'x', dailyLimit: n, kind: k);
      final invalid = throwsA(isA<TallyValidationException>());
      await expectLater(add(0, TallyKind.goal), invalid);
      await expectLater(add(21, TallyKind.goal), invalid);
      for (final (n, k) in [
        (1, TallyKind.goal),
        (20, TallyKind.goal),
        (0, TallyKind.limit),
        (20, TallyKind.limit),
      ]) {
        final c = (await repo.getCategory(await add(n, k)))!;
        expect((c.dailyLimit, c.kind), (n, k));
      }
      final c = (await repo.getCategory(await add(null, TallyKind.goal)))!;
      expect((c.dailyLimit, c.kind), (null, TallyKind.count));
      await expectLater(
          repo.updateCategory(c.id,
              name: 'x', dailyLimit: 0, kind: TallyKind.goal),
          invalid);
    });

    test('limit → goal: today is judged anew, past days as they were',
        () async {
      final oil = (await repo.getActiveCategories()).first; // at most 3
      for (final d in ['2026-03-09', today]) {
        for (var i = 0; i < 4; i++) {
          await repo.incrementTally(d, oil.id);
        }
      }
      await repo.updateCategory(oil.id,
          name: 'Oil', dailyLimit: 4, kind: TallyKind.goal);
      final now = (await repo.getTalliesForDate(today)).single;
      expect((now.limitAtDay, now.kindAtDay, now.overLimit, now.missedGoal),
          (4, TallyKind.goal, false, false));
      TallyEntry past = (await repo.getTalliesForDate('2026-03-09')).single;
      expect((past.limitAtDay, past.kindAtDay, past.overLimit),
          (3, TallyKind.limit, true));
      // Correcting the old day keeps its limit; a new row takes the goal.
      await repo.incrementTally('2026-03-09', oil.id);
      past = (await repo.getTalliesForDate('2026-03-09')).single;
      expect((past.count, past.kindAtDay), (5, TallyKind.limit));
      await repo.incrementTally('2026-03-08', oil.id);
      past = (await repo.getTalliesForDate('2026-03-08')).single;
      expect((past.limitAtDay, past.kindAtDay, past.missedGoal),
          (4, TallyKind.goal, true));
    });

    test('archive keeps old tallies, blocks new ones', () async {
      final oil = (await repo.getActiveCategories()).first;
      await repo.incrementTally('2026-03-09', oil.id);
      await repo.archiveCategory(oil.id);
      expect((await repo.getActiveCategories()).map((c) => c.id),
          isNot(contains(oil.id)));
      expect((await repo.getTalliesForDate('2026-03-09')).single.count, 1);
      await expectLater(repo.incrementTally(today, oil.id),
          throwsA(isA<TallyValidationException>()));
    });

    test('update changes fields and today\'s snapshot only', () async {
      final oil = (await repo.getActiveCategories()).first;
      await repo.incrementTally('2026-03-09', oil.id);
      await repo.incrementTally(today, oil.id);
      await repo.updateCategory(oil.id,
          name: 'Butter', unit: '10 g', dailyLimit: 5, note: 'mine');
      final c = (await repo.getCategory(oil.id))!;
      expect((c.name, c.unit, c.dailyLimit, c.note, c.presetKey),
          ('Butter', '10 g', 5, 'mine', TallyPresetKey.oil));
      expect((await repo.getTalliesForDate(today)).single.limitAtDay, 5);
      expect((await repo.getTalliesForDate('2026-03-09')).single.limitAtDay, 3);
    });

    test('applySuggestedLimits updates fixed categories by preset key', () async {
      final cats = await repo.getActiveCategories();
      await repo.updateCategory(cats[0].id, name: 'Renamed', dailyLimit: 1);
      await repo.applySuggestedLimits(SuggestedLimits.forTarget(3000));
      final after = await repo.getActiveCategories();
      expect(after.map((c) => c.dailyLimit), [5, 2, 2]);
      expect(after.map((c) => c.kind), everyElement(TallyKind.limit));
    });

    test('applySuggestedLimits: Gain sets goals, Lose and Maintain limits',
        () async {
      final nuts = (await repo.getActiveCategories())[1];
      await repo.incrementTally(today, nuts.id);
      // Existing behaviour, kept: "just count" gets a number again.
      await repo.updateCategory(nuts.id, name: 'Nuts', dailyLimit: null);
      await repo.applySuggestedLimits(
          SuggestedLimits.forTarget(3000, goal: WeightGoal.gain));
      Future<List<(int?, TallyKind)>> all() async => [
            for (final c in await repo.getActiveCategories())
              (c.dailyLimit, c.kind)
          ];
      expect(await all(),
          [(5, TallyKind.goal), (2, TallyKind.goal), (2, TallyKind.limit)]);
      expect((await repo.getTalliesForDate(today)).single.kindAtDay,
          TallyKind.goal);
      for (final g in [WeightGoal.lose, WeightGoal.maintain]) {
        await repo.applySuggestedLimits(
            SuggestedLimits.forTarget(3000, goal: WeightGoal.gain));
        await repo
            .applySuggestedLimits(SuggestedLimits.forTarget(3000, goal: g));
        expect(await all(), [
          (5, TallyKind.limit),
          (2, TallyKind.limit),
          (2, TallyKind.limit)
        ]);
      }
    });

    // Owner decision for 0.7: "just count" gets a number again, but no tally
    // is ever lost and past days keep the rule they were logged with.
    test('applySuggestedLimits keeps all tallies of a "just count" category',
        () async {
      final oil = (await repo.getActiveCategories())[0];
      await repo.updateCategory(oil.id, name: 'Oil', dailyLimit: null);
      const past = '2026-03-09';
      for (var i = 0; i < 4; i++) {
        await repo.incrementTally(past, oil.id);
        await repo.incrementTally(today, oil.id);
      }
      await repo.applySuggestedLimits(SuggestedLimits.forTarget(2025));
      final after = (await repo.getCategory(oil.id))!;
      expect((after.dailyLimit, after.kind), (3, TallyKind.limit));

      final then = (await repo.getTalliesForDate(past)).single;
      expect((then.count, then.limitAtDay, then.kindAtDay, then.overLimit),
          (4, null, TallyKind.count, false));
      final now = (await repo.getTalliesForDate(today)).single;
      expect((now.count, now.limitAtDay, now.kindAtDay, now.overLimit),
          (4, 3, TallyKind.limit, true));
    });
  });

  test('applySuggestedLimits skips archived categories completely', () async {
    final [oil, nuts, _] = await repo.getActiveCategories();
    await repo.updateCategory(nuts.id, name: 'Nuts', dailyLimit: null);
    for (final c in [oil, nuts]) {
      await repo.incrementTally(today, c.id);
      await repo.archiveCategory(c.id);
    }
    await repo.applySuggestedLimits(
        SuggestedLimits.forTarget(3000, goal: WeightGoal.gain));
    expect([
      for (final c in await repo.getAllCategories())
        (c.dailyLimit, c.kind, c.archived)
    ], [
      (3, TallyKind.limit, true),
      (null, TallyKind.count, true),
      (2, TallyKind.limit, false), // Sweets, still active: applied
    ]);
    expect([
      for (final e in await repo.getTalliesForDate(today))
        (e.count, e.limitAtDay, e.kindAtDay)
    ], [
      (1, 3, TallyKind.limit),
      (1, null, TallyKind.count),
    ]);
  });

  group('tallies', () {
    test('increment / decrement never below 0, snapshot stored', () async {
      final nuts = (await repo.getActiveCategories())[1];
      expect(await repo.decrementTally(today, nuts.id), 0);
      expect(await repo.getTalliesForDate(today), isEmpty);
      expect(await repo.incrementTally(today, nuts.id), 1);
      expect(await repo.incrementTally(today, nuts.id), 2);
      final e = (await repo.getTalliesForDate(today)).single;
      expect((e.count, e.limitAtDay, e.overLimit), (2, 1, true));
      expect(await repo.decrementTally(today, nuts.id), 1);
      expect(await repo.decrementTally(today, nuts.id), 0);
      expect(await repo.decrementTally(today, nuts.id), 0);
      expect(await repo.getTalliesForDate(today), isEmpty);
    });

    test('stops at 42 a day, today and on a past day', () async {
      expect(TallyRules.maxCountPerDay, 42);
      final oil = (await repo.getActiveCategories()).first;
      for (final day in [today, '2026-03-01']) {
        for (var i = 0; i < 41; i++) {
          await repo.incrementTally(day, oil.id);
        }
        Future<int> stored() async =>
            (await repo.getTalliesForDate(day)).single.count;
        expect(await stored(), 41);
        expect(await repo.incrementTally(day, oil.id), 42);
        expect(await repo.incrementTally(day, oil.id), 42);
        expect(await stored(), 42);
        expect(await repo.decrementTally(day, oil.id), 41);
        expect(await stored(), 41);
      }
    });

    test('a stored count above 42 is only ever lowered by −', () async {
      // Possible with data of an older version, which allowed 99.
      final oil = (await repo.getActiveCategories()).first;
      final raw = await factory.openDatabase(path,
          options: OpenDatabaseOptions(singleInstance: false));
      for (final day in [today, '2026-03-01']) {
        await raw.insert('tally_entries', {
          'date': day, 'category_id': oil.id, 'count': 50, 'limit_at_day': 3,
        });
      }
      await raw.close();
      for (final day in [today, '2026-03-01']) {
        Future<int> stored() async =>
            (await repo.getTalliesForDate(day)).single.count;
        expect(await stored(), 50);
        expect(await repo.incrementTally(day, oil.id), 50);
        await repo.applySuggestedLimits(SuggestedLimits.forTarget(3000));
        expect(await stored(), 50);
        expect(await repo.decrementTally(day, oil.id), 49);
        expect(await repo.incrementTally(day, oil.id), 49);
        expect(await stored(), 49);
      }
    });

    test('past day keeps its snapshot after a limit change', () async {
      final oil = (await repo.getActiveCategories()).first;
      await repo.incrementTally('2026-03-01', oil.id);
      await repo.updateCategory(oil.id, name: 'Oil', dailyLimit: 1);
      await repo.incrementTally('2026-03-01', oil.id);
      expect((await repo.getTalliesForDate('2026-03-01')).single.limitAtDay, 3);
    });

    test('invalid date rejected', () async {
      final oil = (await repo.getActiveCategories()).first;
      await expectLater(repo.incrementTally('2026-02-30', oil.id),
          throwsA(isA<TallyValidationException>()));
      await expectLater(repo.incrementTally("x' OR 1=1 --", oil.id),
          throwsA(isA<TallyValidationException>()));
    });

    test('range query', () async {
      final oil = (await repo.getActiveCategories()).first;
      for (final d in ['2026-02-28', '2026-03-01', '2026-03-05', '2026-03-11']) {
        await repo.incrementTally(d, oil.id);
      }
      final r = await repo.getTalliesInRange('2026-03-01', '2026-03-10');
      expect(r.map((e) => e.date), ['2026-03-01', '2026-03-05']);
    });
  });

  group('delete a day', () {
    // Counts what watchers see: the initial query plus one per change signal.
    Future<int> emissionsDuring(Future<void> Function() action) async {
      var n = 0;
      final sub = repo.watchAllEntries().listen((_) => n++);
      Future<void> settle() =>
          Future<void>.delayed(const Duration(milliseconds: 150));
      await settle();
      expect(n, 1);
      await action();
      await settle();
      unawaited(sub.cancel()); // completes only with the next event
      return n - 1;
    }

    late int oil, nuts;
    setUp(() async {
      final cats = await repo.getActiveCategories();
      oil = cats[0].id;
      nuts = cats[1].id;
      for (final d in ['2026-03-08', '2026-03-09']) {
        await repo.upsertEntry(d, 80);
        await repo.incrementTally(d, oil);
        await repo.incrementTally(d, nuts);
      }
    });

    test('deleteDay removes weight and tallies of that day only, one signal',
        () async {
      await repo.archiveCategory(oil); // a past day includes archived ones
      expect(await emissionsDuring(() => repo.deleteDay('2026-03-09', keepArchived: false)), 1);
      expect(await repo.getEntryForDate('2026-03-09'), isNull);
      expect(await repo.getTalliesForDate('2026-03-09'), isEmpty);
      expect(await repo.getEntryForDate('2026-03-08'), isNotNull);
      expect(await repo.getTalliesForDate('2026-03-08'), hasLength(2));
      expect(await repo.getAllCategories(), hasLength(3));
    });

    test('deleteTalliesForDate keeps the weight, one signal', () async {
      expect(
          await emissionsDuring(() =>
              repo.deleteTalliesForDate('2026-03-09', keepArchived: false)),
          1);
      expect(await repo.getTalliesForDate('2026-03-09'), isEmpty);
      expect((await repo.getEntryForDate('2026-03-09'))!.weightKg, 80);
      expect(await repo.getTalliesForDate('2026-03-08'), hasLength(2));
    });

    test('keepArchived: tallies of archived categories stay', () async {
      await repo.upsertEntry(today, 80);
      await repo.incrementTally(today, oil);
      await repo.incrementTally(today, nuts);
      await repo.archiveCategory(oil);
      await repo.deleteDay(today, keepArchived: true);
      expect(await repo.getEntryForDate(today), isNull);
      expect((await repo.getTalliesForDate(today)).single.categoryId, oil);
      // The caller decides, not the clock: the same for a past day.
      await repo.deleteTalliesForDate('2026-03-09', keepArchived: true);
      expect((await repo.getTalliesForDate('2026-03-09')).single.categoryId, oil);
    });

    test('hostile date text deletes nothing', () async {
      await repo.deleteDay("x' OR 1=1 --", keepArchived: false);
      await repo.deleteTalliesForDate("x' OR 1=1 --", keepArchived: true);
      expect(await repo.getAllEntries(), hasLength(2));
      expect(await repo.getTallyCsvRows(), hasLength(4));
    });
  });

  group('daysWithinLimit (E11)', () {
    test('weight-only day within; empty day not; over-limit day not', () async {
      final cats = await repo.getActiveCategories();
      final oil = cats[0], nuts = cats[1];
      final coffee = await repo.addCategory(name: 'Coffee', dailyLimit: null);
      // Window 03-04..03-10 (7 days):
      // 03-10: tally within (oil 1/3)            → within
      // 03-09: over (nuts 2/1) plus a weight      → logged, not within
      // 03-08: just-count only (coffee 6)         → within
      // 03-07: weight only, no tallies            → within (counts are 0)
      // 03-06: tally added and removed, no weight → unlogged, not within
      // 03-05, 03-04: nothing                     → unlogged
      // 03-03: within, but outside the 7-day window
      await repo.incrementTally('2026-03-10', oil.id);
      await repo.incrementTally('2026-03-09', nuts.id);
      await repo.incrementTally('2026-03-09', nuts.id);
      await repo.upsertEntry('2026-03-09', 80.0);
      for (var i = 0; i < 6; i++) {
        await repo.incrementTally('2026-03-08', coffee);
      }
      await repo.upsertEntry('2026-03-07', 80.2);
      await repo.incrementTally('2026-03-06', oil.id);
      await repo.decrementTally('2026-03-06', oil.id);
      await repo.upsertEntry('2026-03-03', 80.4);

      final r = await repo.daysWithinLimit(days: 7);
      expect((r.withinLimit, r.loggedDays, r.totalDays), (3, 4, 7));
      final r8 = await repo.daysWithinLimit(days: 8);
      expect((r8.withinLimit, r8.loggedDays), (4, 5));
    });

    test('window with no entries at all → 0 within', () async {
      final r = await repo.daysWithinLimit(days: 7);
      expect((r.withinLimit, r.loggedDays), (0, 0));
    });

    test('goals: a day counts only when the goal was reached', () async {
      final oil = (await repo.getActiveCategories()).first;
      await repo.updateCategory(oil.id,
          name: 'Oil', dailyLimit: 2, kind: TallyKind.goal);
      Future<int> onTarget() async =>
          (await repo.daysWithinLimit(days: 1)).withinLimit;
      await repo.upsertEntry(today, 80); // logged, but 0 of 2
      expect(await onTarget(), 0);
      await repo.incrementTally(today, oil.id);
      expect(await onTarget(), 0);
      await repo.incrementTally(today, oil.id);
      expect(await onTarget(), 1);
      await repo.incrementTally(today, oil.id); // above stays reached
      expect(await onTarget(), 1);
    });

    test('an archived goal no longer has to be reached', () async {
      final oil = (await repo.getActiveCategories()).first;
      await repo.updateCategory(oil.id,
          name: 'Oil', dailyLimit: 2, kind: TallyKind.goal);
      await repo.upsertEntry(today, 80); // logged, 0 of 2
      expect((await repo.daysWithinLimit(days: 1)).withinLimit, 0);
      await repo.archiveCategory(oil.id);
      expect((await repo.daysWithinLimit(days: 1)).withinLimit, 1);
    });

    test('isDayWithinLimit rules', () {
      TallyEntry goal(int count) => TallyEntry(
          date: today, categoryId: 1, count: count, limitAtDay: 2,
          kindAtDay: TallyKind.goal);
      expect(isDayWithinLimit([goal(1)], goalCategoryIds: {1}), isFalse);
      expect(isDayWithinLimit([goal(2)], goalCategoryIds: {1}), isTrue);
      expect(isDayWithinLimit([goal(9)]), isTrue);
      expect(isDayWithinLimit([goal(2)], goalCategoryIds: {1, 2}), isFalse);
      expect(isDayWithinLimit(const [], hasWeight: true, goalCategoryIds: {1}),
          isFalse);
      const over =
          TallyEntry(date: today, categoryId: 1, count: 1, limitAtDay: 0);
      const atLimit =
          TallyEntry(date: today, categoryId: 1, count: 3, limitAtDay: 3);
      expect(isDayWithinLimit(const [over]), isFalse);
      expect(isDayWithinLimit(const [over], hasWeight: true), isFalse);
      expect(isDayWithinLimit(const [atLimit]), isTrue);
      expect(isDayWithinLimit(const []), isFalse);
      expect(isDayWithinLimit(const [], hasWeight: true), isTrue);
    });
  });

  group('deleteAllData', () {
    test('wipes weights, tallies, categories, prefs; re-seeds defaults', () async {
      SharedPreferences.setMockInitialValues({
        EnergyPrefs.keyAge: 40,
        EnergyPrefs.keyMeasuredKcal: 2500.0,
        'theme': 'dark', // unrelated pref must survive
      });
      await repo.upsertEntry(today, 90);
      final custom = await repo.addCategory(name: 'Beer', dailyLimit: 0);
      await repo.incrementTally(today, custom);

      await repo.deleteAllData();

      expect(await repo.getAllEntries(), isEmpty);
      expect(await repo.getTallyCsvRows(), isEmpty);
      final cats = await repo.getAllCategories();
      expect(cats.map((c) => c.presetKey),
          [TallyPresetKey.oil, TallyPresetKey.nuts, TallyPresetKey.snacks]);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(EnergyPrefs.keyAge), isNull);
      expect(prefs.getDouble(EnergyPrefs.keyMeasuredKcal), isNull);
      expect(prefs.getString('theme'), 'dark');
    });
  });

  test('getTallyCsvRows joins name, unit and snapshot limit', () async {
    final coffee =
        await repo.addCategory(name: 'Coffee', unit: 'cup', dailyLimit: null);
    final oil = (await repo.getActiveCategories()).first;
    await repo.incrementTally(today, coffee);
    await repo.incrementTally(today, oil.id);
    await repo.incrementTally(today, oil.id);
    final rows = await repo.getTallyCsvRows();
    expect(rows.map((r) => (r.date, r.category, r.unit, r.limit, r.count)), [
      (today, 'Oil and spreads', '1 tbsp', 3, 2),
      (today, 'Coffee', 'cup', null, 1),
    ]);
  });

  group('weight entries (security sweep)', () {
    test('upsertEntry accepts the plausible range 20–500 kg', () async {
      await repo.upsertEntry('2026-03-01', 20);
      await repo.upsertEntry('2026-03-02', 500);
      expect((await repo.getAllEntries()).map((e) => e.weightKg), [20, 500]);
    });

    test('upsertEntry rejects bad dates and implausible weights', () async {
      for (final date in ['2026-02-30', "2026-03-01'; DROP TABLE x;--", '']) {
        await expectLater(
            repo.upsertEntry(date, 80), throwsA(isA<ArgumentError>()),
            reason: date);
      }
      for (final kg in [19.9, 500.1, 0.0, double.nan, double.infinity]) {
        await expectLater(
            repo.upsertEntry('2026-03-01', kg), throwsA(isA<ArgumentError>()),
            reason: '$kg');
      }
      expect(await repo.getAllEntries(), isEmpty);
    });
  });

  group('CSV import batching', () {
    // 1000 consecutive days starting 2020-01-01, weights 70.0–79.9 kg.
    List<WeightEntry> rows() {
      final buf = StringBuffer('date,weight_kg\n');
      for (var i = 0; i < 1000; i++) {
        final d = DateTime(2020, 1, 1 + i);
        buf.writeln('${dateToString(d)},${70 + (i % 100) / 10}');
      }
      return parseCsv(buf.toString());
    }

    test('1000-row import: all stored, one change notification', () async {
      final entries = rows();
      expect(entries, hasLength(1000));
      var emissions = 0;
      final sub = repo.watchAllEntries().listen((_) => emissions++);
      // The FFI database answers from another isolate: wait in real time.
      Future<void> until(int n) async {
        for (var i = 0; i < 200 && emissions < n; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }

      await until(1);
      expect(emissions, 1); // initial query
      expect(await repo.upsertEntries(entries), 1000);
      await until(2);
      // Give any further (unwanted) per-row notifications time to arrive.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(emissions, 2, reason: 'one re-query for the whole import');
      // Not awaited: cancelling the async* watcher completes only after its
      // next event, which never comes here.
      unawaited(sub.cancel());
      final stored = await repo.getAllEntries();
      expect(stored, hasLength(1000));
      expect(stored.first.date, '2020-01-01');
      expect(stored.last.weightKg, closeTo(79.9, 1e-9));
    });

    test('import replaces existing days', () async {
      await repo.upsertEntry('2020-01-01', 90);
      await repo.upsertEntries(rows());
      expect((await repo.getEntryForDate('2020-01-01'))!.weightKg, 70);
    });

    test('one invalid entry: nothing is stored', () async {
      final entries = [...rows(), const WeightEntry(date: '2023-01-01', weightKg: 600)];
      await expectLater(
          repo.upsertEntries(entries), throwsA(isA<ArgumentError>()));
      expect(await repo.getAllEntries(), isEmpty);
    });
  });
}

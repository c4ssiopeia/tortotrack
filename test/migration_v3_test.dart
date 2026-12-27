// Database version 2 → 3 (v0.7): categories can be goals, numbers go to 20.
// The old databases are built with the literal SQL of the released versions,
// not with the app's own code, so a change there cannot hide a mistake here.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/database/schema.dart';

const _v1Weights = '''
  CREATE TABLE weight_entries (
    date      TEXT PRIMARY KEY,
    weight_kg REAL NOT NULL
  )
''';
const _v2Categories = '''
  CREATE TABLE categories (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    name        TEXT    NOT NULL,
    unit        TEXT    NOT NULL DEFAULT '',
    daily_limit INTEGER NULL CHECK (daily_limit BETWEEN 0 AND 8),
    sort_order  INTEGER NOT NULL,
    archived    INTEGER NOT NULL DEFAULT 0,
    note        TEXT    NULL,
    preset_key  TEXT    NULL
  )
''';
const _v2Tallies = '''
  CREATE TABLE tally_entries (
    date         TEXT    NOT NULL,
    category_id  INTEGER NOT NULL REFERENCES categories(id),
    count        INTEGER NOT NULL CHECK (count >= 0),
    limit_at_day INTEGER NULL,
    PRIMARY KEY (date, category_id)
  )
''';

const _categoryRows = <Map<String, Object?>>[
  // Ids with gaps, as after "Delete all data"; one renamed, one archived.
  {'id': 4, 'name': 'Öl', 'unit': '1 tbsp', 'daily_limit': 8, 'sort_order': 0,
    'archived': 0, 'note': null, 'preset_key': 'oil'},
  {'id': 5, 'name': 'Nuts and nut butter', 'unit': '25 g', 'daily_limit': 0,
    'sort_order': 1, 'archived': 0, 'note': null, 'preset_key': 'nuts'},
  {'id': 7, 'name': 'Water', 'unit': '', 'daily_limit': null, 'sort_order': 2,
    'archived': 0, 'note': 'a, "b"\nc', 'preset_key': null},
  {'id': 9, 'name': 'Old', 'unit': 'x', 'daily_limit': 2, 'sort_order': 3,
    'archived': 1, 'note': null, 'preset_key': null},
];
const _tallyRows = <Map<String, Object?>>[
  {'date': '2026-03-01', 'category_id': 4, 'count': 9, 'limit_at_day': 3},
  {'date': '2026-03-01', 'category_id': 7, 'count': 99, 'limit_at_day': null},
  {'date': '2026-03-02', 'category_id': 9, 'count': 1, 'limit_at_day': 2},
  {'date': '2026-03-10', 'category_id': 5, 'count': 1, 'limit_at_day': 0},
];

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;
  late Directory tmp;
  late String path;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('tortotrack_v3');
    path = p.join(tmp.path, 'test.db');
  });
  tearDown(() => tmp.delete(recursive: true));

  AppDatabase app([String? file]) => AppDatabase(
        opener: () => openAppDatabase(factory, file ?? path),
        clock: () => DateTime(2026, 3, 10, 12),
      );

  Future<void> createV1(String file) async {
    final d = await factory.openDatabase(file,
        options: OpenDatabaseOptions(
            version: 1, onCreate: (d, _) => d.execute(_v1Weights)));
    await d.insert('weight_entries', {'date': '2026-01-01', 'weight_kg': 80.4});
    await d.close();
  }

  Future<void> createV2(String file) async {
    final d = await factory.openDatabase(file,
        options: OpenDatabaseOptions(
          version: 2,
          onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
          onCreate: (d, _) async {
            await d.execute(_v1Weights);
            await d.execute(_v2Categories);
            await d.execute(_v2Tallies);
          },
        ));
    await d.insert('weight_entries', {'date': '2026-01-01', 'weight_kg': 80.4});
    for (final r in _categoryRows) {
      await d.insert('categories', r);
    }
    for (final r in _tallyRows) {
      await d.insert('tally_entries', r);
    }
    await d.close();
  }

  /// All table definitions, by name.
  Future<Map<String, String>> schemaOf(String file) async {
    final d = await factory.openDatabase(file);
    final rows = await d.rawQuery(
        "SELECT name, sql FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%'");
    expect(await d.getVersion(), 3);
    await d.close();
    return {for (final r in rows) r['name'] as String: r['sql'] as String};
  }

  test('v2 → v3 keeps every row; all existing numbers are limits', () async {
    await createV2(path);
    final repo = app();
    expect((await repo.getEntryForDate('2026-01-01'))!.weightKg, 80.4);
    await repo.close();

    final d = await factory.openDatabase(path);
    expect(await d.query('categories', orderBy: 'id'),
        [for (final r in _categoryRows) {...r, 'kind': 'limit'}]);
    expect(await d.query('tally_entries', orderBy: 'date, category_id'),
        [for (final r in _tallyRows) {...r, 'kind_at_day': 'limit'}]);
    expect(await d.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    expect(await d.rawQuery('PRAGMA integrity_check'), [
      {'integrity_check': 'ok'}
    ]);
    final fk = await d.rawQuery('PRAGMA foreign_key_list(tally_entries)');
    expect(fk.single['table'], 'categories');
    await d.close();
  });

  // Real obstacles inside the file make the upgrade fail: a table with the
  // name of the second new one (nothing dropped yet), and a view that blocks
  // the final rename (both old tables already dropped).
  for (final (stage, obstacle, remove) in [
    ('early', 'CREATE TABLE tally_entries_v3 (x)', 'DROP TABLE tally_entries_v3'),
    ('late', 'CREATE VIEW v AS SELECT id FROM categories', 'DROP VIEW v'),
  ]) {
    test('v2 → v3 failing $stage: still version 2 with identical data',
        () async {
      await createV2(path);
      Future<List<Object?>> content() async {
        final d = await factory.openDatabase(path);
        final all = [
          await d.getVersion(),
          await d.query('sqlite_master', orderBy: 'name'),
          for (final t in ['weight_entries', 'categories', 'tally_entries'])
            await d.query(t),
        ];
        await d.close();
        return all;
      }

      Future<void> run(String sql) async {
        final d = await factory.openDatabase(path);
        await d.execute(sql);
        await d.close();
      }

      await run(obstacle);
      final before = await content();
      expect(before.first, 2);
      await expectLater(
          openAppDatabase(factory, path), throwsA(isA<DatabaseException>()));
      expect(await content(), before);

      // Without the obstacle the same file upgrades.
      await run(remove);
      final repo = app();
      addTearDown(repo.close);
      expect(await repo.getAllCategories(), hasLength(4));
      expect(await repo.getTallyCsvRows(), hasLength(4));
    });
  }

  test('a database of a newer app is refused and left unchanged', () async {
    await createV2(path);
    await (await openAppDatabase(factory, path)).close();
    final d = await factory.openDatabase(path);
    await d.setVersion(kDbVersion + 1);
    await d.close();
    final before = await File(path).readAsBytes();
    await expectLater(
        openAppDatabase(factory, path),
        throwsA(isA<NewerDatabaseException>().having((e) => '$e', 'message',
            allOf(contains('newer version'), contains('not changed')))));
    expect(await File(path).readAsBytes(), before);
  });

  test('v2 → v3: the app works on afterwards', () async {
    await createV2(path);
    final repo = app();
    addTearDown(repo.close);
    final cats = await repo.getActiveCategories();
    expect(cats.map((c) => (c.name, c.dailyLimit, c.kind)), [
      ('Öl', 8, TallyKind.limit),
      ('Nuts and nut butter', 0, TallyKind.limit),
      ('Water', null, TallyKind.count),
    ]);
    expect((await repo.getTalliesForDate('2026-03-01')).first.overLimit, isTrue);
    // New ids continue after the old ones, and numbers above 8 are allowed.
    final id = await repo.addCategory(
        name: 'Steps', dailyLimit: 20, kind: TallyKind.goal);
    expect(id, 10);
    expect(await repo.incrementTally('2026-03-10', id), 1);
    // The foreign key still protects the tallies.
    final raw = await openAppDatabase(factory, path);
    await expectLater(
        raw.insert('tally_entries',
            {'date': '2026-03-10', 'category_id': 999, 'count': 1}),
        throwsA(isA<DatabaseException>()));
  });

  test('v1 → v3 keeps weights and seeds the three limits', () async {
    await createV1(path);
    final repo = app();
    addTearDown(repo.close);
    expect((await repo.getEntryForDate('2026-01-01'))!.weightKg, 80.4);
    expect(
        (await repo.getActiveCategories())
            .map((c) => (c.presetKey, c.dailyLimit, c.kind)),
        [
          ('oil', 3, TallyKind.limit),
          ('nuts', 1, TallyKind.limit),
          ('snacks', 1, TallyKind.limit),
        ]);
  });

  test('fresh, v1 and v2 databases end with the same schema', () async {
    final files = [for (final n in ['fresh', 'v1', 'v2']) p.join(tmp.path, n)];
    await createV1(files[1]);
    await createV2(files[2]);
    for (final f in files) {
      final repo = app(f);
      await repo.getAllCategories();
      await repo.close();
    }
    final fresh = await schemaOf(files[0]);
    expect(fresh.keys, unorderedEquals(
        ['weight_entries', 'categories', 'tally_entries']));
    // Whitespace of the hand-written v1 SQL above does not matter.
    Map<String, String> flat(Map<String, String> m) =>
        m.map((k, v) => MapEntry(k, v.replaceAll(RegExp(r'\s+'), ' ')));
    expect(flat(await schemaOf(files[1])), flat(fresh));
    expect(flat(await schemaOf(files[2])), flat(fresh));
  });

  test('the database itself refuses unknown kinds and numbers above 20',
      () async {
    final d = await openAppDatabase(factory, path);
    addTearDown(d.close);
    for (final values in [
      {'kind': 'other'},
      {'daily_limit': 21},
      {'daily_limit': -1},
    ]) {
      await expectLater(d.update('categories', values),
          throwsA(isA<DatabaseException>()), reason: '$values');
    }
    await d.insert('tally_entries',
        {'date': '2026-03-10', 'category_id': 1, 'count': 1});
    await expectLater(d.update('tally_entries', {'kind_at_day': 'other'}),
        throwsA(isA<DatabaseException>()));
  });

  test('odd kinds from elsewhere read as a limit instead of crashing',
      () async {
    final repo = app();
    addTearDown(repo.close);
    await repo.incrementTally('2026-03-10', 1);
    final d = await openAppDatabase(factory, path);
    await d.execute('PRAGMA ignore_check_constraints = ON');
    await d.update('categories', {'kind': 'future'});
    await d.update('tally_entries', {'kind_at_day': 'future'});
    expect((await repo.getActiveCategories()).first.kind, TallyKind.limit);
    expect((await repo.getTalliesForDate('2026-03-10')).single.kindAtDay,
        TallyKind.limit);
    expect((await repo.getTallyCsvRows()).single.kind, TallyKind.limit);
    for (final odd in [null, 7, '', 'GOAL']) {
      expect(TallyKind.fromDb(odd, 3), TallyKind.limit, reason: '$odd');
    }
  });
}

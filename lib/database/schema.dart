import 'package:sqflite/sqflite.dart';
import '../src/tally_presets.dart';

// Database schema and migrations.
//
// Version history:
//   1 (v0.1–v0.5.x): weight_entries only.
//   2 (v0.6.0):      + categories, + tally_entries (weights untouched).
//   3 (v0.7.0):      + categories.kind, + tally_entries.kind_at_day ('limit' or
//                    'goal'); daily_limit goes up to 20 instead of 8.
//
// Rule: never change an old migration step; add a new version instead, so
// every installed database walks the same path.

const int kDbVersion = 3;

/// The database file was written by a newer app version (see [openAppDatabase]).
class NewerDatabaseException implements Exception {
  const NewerDatabaseException(this.found);

  /// Version of the file; this app knows up to [kDbVersion].
  final int found;

  @override
  String toString() => 'Your data was saved by a newer version of tortotrack '
      '(database version $found, this app knows up to $kDbVersion). '
      'Please install the newer app again. Your data was not changed.';
}

/// Opens (and creates / migrates) the app database at [path] using
/// [factory]. Tests pass the FFI factory and a temp path.
Future<Database> openAppDatabase(DatabaseFactory factory, String path) {
  return factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: kDbVersion,
      // Enforce the tally_entries → categories reference.
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await _createV1(db);
        await _migrateV1toV2(db);
        await _migrateV2toV3(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _migrateV1toV2(db);
        if (oldVersion < 3) await _migrateV2toV3(db);
      },
      // Without this, sqflite would open a newer file and write the lower
      // version number into it; the next upgrade would then migrate data that
      // is already migrated. Throwing rolls back and leaves the file as it is.
      // Never onDatabaseDowngradeDelete: it deletes all data.
      onDowngrade: (db, oldVersion, newVersion) =>
          throw NewerDatabaseException(oldVersion),
    ),
  );
}

Future<void> _createV1(DatabaseExecutor db) => db.execute('''
  CREATE TABLE weight_entries (
    date      TEXT PRIMARY KEY,
    weight_kg REAL NOT NULL
  )
''');

Future<void> _migrateV1toV2(DatabaseExecutor db) async {
  // daily_limit NULL = "just count". preset_key / note are optional extras
  // (stable identity of built-in categories, info text for custom ones).
  await db.execute('''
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
  ''');
  await db.execute('''
    CREATE TABLE tally_entries (
      date         TEXT    NOT NULL,
      category_id  INTEGER NOT NULL REFERENCES categories(id),
      count        INTEGER NOT NULL CHECK (count >= 0),
      limit_at_day INTEGER NULL,
      PRIMARY KEY (date, category_id)
    )
  ''');
  await seedDefaultCategories(db);
}

Future<void> _migrateV2toV3(DatabaseExecutor db) async {
  // SQLite cannot change a CHECK, and version 2 allowed a daily_limit of at
  // most 8. So both tables are built anew, filled and renamed. The order
  // matters because foreign keys are on (and cannot be switched off inside
  // the migration's transaction): the new tally table points to the new
  // category table, so no old row loses its category at any time. The final
  // rename also updates that reference.
  //
  // "Just count" stays "daily_limit / limit_at_day is NULL"; kind is then
  // 'limit' and has no meaning.
  await db.execute('''
    CREATE TABLE categories_v3 (
      id          INTEGER PRIMARY KEY AUTOINCREMENT,
      name        TEXT    NOT NULL,
      unit        TEXT    NOT NULL DEFAULT '',
      daily_limit INTEGER NULL CHECK (daily_limit BETWEEN 0 AND 20),
      sort_order  INTEGER NOT NULL,
      archived    INTEGER NOT NULL DEFAULT 0,
      note        TEXT    NULL,
      preset_key  TEXT    NULL,
      kind        TEXT    NOT NULL DEFAULT 'limit'
                  CHECK (kind IN ('limit', 'goal'))
    )
  ''');
  await db.execute('''
    INSERT INTO categories_v3
      (id, name, unit, daily_limit, sort_order, archived, note, preset_key)
    SELECT id, name, unit, daily_limit, sort_order, archived, note, preset_key
    FROM categories
  ''');
  await db.execute('''
    CREATE TABLE tally_entries_v3 (
      date         TEXT    NOT NULL,
      category_id  INTEGER NOT NULL REFERENCES categories_v3(id),
      count        INTEGER NOT NULL CHECK (count >= 0),
      limit_at_day INTEGER NULL,
      kind_at_day  TEXT    NOT NULL DEFAULT 'limit'
                   CHECK (kind_at_day IN ('limit', 'goal')),
      PRIMARY KEY (date, category_id)
    )
  ''');
  await db.execute('''
    INSERT INTO tally_entries_v3 (date, category_id, count, limit_at_day)
    SELECT date, category_id, count, limit_at_day FROM tally_entries
  ''');
  await db.execute('DROP TABLE tally_entries');
  await db.execute('DROP TABLE categories');
  await db.execute('ALTER TABLE categories_v3 RENAME TO categories');
  await db.execute('ALTER TABLE tally_entries_v3 RENAME TO tally_entries');
}

/// Inserts the three fixed categories (see [fixedTallyPresets]). Also part of
/// the v1 → v2 step, so it may only use columns that version 2 has.
Future<void> seedDefaultCategories(DatabaseExecutor db) async {
  for (var i = 0; i < fixedTallyPresets.length; i++) {
    final p = fixedTallyPresets[i];
    await db.insert('categories', {
      'name': p.name,
      'unit': p.defaultUnit,
      'daily_limit': p.defaultLimit,
      'sort_order': i,
      'archived': 0,
      'preset_key': p.key,
    });
  }
}

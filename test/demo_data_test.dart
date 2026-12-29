// The app must start empty. Invented weights only come with an explicit flag:
//   flutter test --dart-define=DEMO_DATA=true test/demo_data_test.dart
// runs the same checks with the flag set.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/database/tally_models.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/src/demo_data.dart';
import 'package:tortotrack/src/weekly_trend.dart';

import 'today_test_utils.dart';

void main() {
  test('demo data only with DEMO_DATA=true', () {
    // Tests are debug builds, so only the flag decides here.
    const flag = String.fromEnvironment('DEMO_DATA');
    expect(seedDemoData, flag == 'true');
  });

  test('the gate is a const and guards the only call', () {
    final gate = File('lib/src/demo_data.dart').readAsStringSync();
    expect(
        gate,
        contains('const bool seedDemoData = '
            "kDebugMode && bool.fromEnvironment('DEMO_DATA');"));
    final calls = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          for (final line in f.readAsLinesSync())
            if (line.contains('seedDummyData(') && !line.contains('Future<'))
              line.trim(),
    ];
    expect(calls, ['if (seedDemoData) await db.seedDummyData();']);
  });

  test('a fresh database has no weights and no tallies', () async {
    final db = newTestDb();
    expect(await db.getAllEntries(), isEmpty);
    expect(await db.getTalliesInRange('0000-01-01', '9999-12-31'), isEmpty);
    await db.close();
  });

  test('demo data leaves existing weights alone', () async {
    final db = newTestDb();
    await db.upsertEntry('2026-01-05', 70);
    await db.seedDummyData();
    expect((await db.getAllEntries()).map((e) => (e.date, e.weightKg)),
        [('2026-01-05', 70.0)]);
    await db.close();
  });

  test('demo data covers the cases worth looking at', () async {
    final db = newTestDb();
    await db.seedDummyData();
    final weights = await db.getAllEntries();
    expect(weights.length, greaterThan(80));
    final map = {for (final e in weights) e.date: e.weightKg};
    final trend = calculateTrend(map);
    final days = trend.keys.toList()..sort();
    // The break leaves a hole in the trend, the last week is complete.
    expect(
        stringToDate(days.last).difference(stringToDate(days.first)).inDays + 1,
        greaterThan(days.length));
    expect(weeklyTrend(trend, days.last).days, 7);
    final categories = await db.getActiveCategories();
    expect(categories.map((c) => c.name).last, demoCategories.last.name);
    final tallies = await db.getTalliesInRange('0000-01-01', '9999-12-31');
    expect({for (final t in tallies) t.categoryId}.length, categories.length);
    expect(tallies.any((t) => t.overLimit), isTrue);
    final goal = categories.singleWhere((c) => c.kind == TallyKind.goal);
    expect(
        tallies.where((t) => t.categoryId == goal.id).map((t) => t.kindAtDay),
        everyElement(TallyKind.goal));
    // A second start changes nothing.
    await db.seedDummyData();
    expect((await db.getAllEntries()).length, weights.length);
    expect((await db.getActiveCategories()).length, categories.length);
    await db.close();
  });

  test('normal builds use the normal database file, demo builds their own', () {
    final source = File('lib/database/database.dart').readAsStringSync();
    expect(
        source,
        contains("    const name = "
            "seedDemoData ? demoDatabaseName : 'tortotrack.db';\n"));
    expect(demoDatabaseName, 'tortotrack-demo.db');
    // Both places that build the path (Android, desktop) use that name, and
    // the real file is named nowhere else.
    expect(source,
        contains('      dbPath = p.join(await getDatabasesPath(), name);\n'));
    expect(source, contains('      dbPath = p.join(dir.path, name);\n'));
    expect('p.join('.allMatches(source).length, 2);
    expect('tortotrack.db'.allMatches(source).length, 1);
  });

  test('only a demo build uses its own settings, set before the first read',
      () {
    final source = File('lib/main.dart').readAsStringSync();
    final own = source.indexOf('  if (seedDemoData) {\n'
        '    await useDemoPrefs();\n'
        '  } else {\n'
        '    await _migrateLegacyDatabase();\n'
        '  }\n');
    expect(own, isNonNegative);
    expect(source.indexOf('SharedPreferences.getInstance()'), greaterThan(own));
    final calls = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          for (final line in f.readAsLinesSync())
            if (RegExp(r'useDemoPrefs\(|setPrefix\(|DemoPrefsStore\(')
                .hasMatch(line))
              line.trim(),
    ];
    expect(
        calls,
        unorderedEquals([
          'await useDemoPrefs();',
          'Future<void> useDemoPrefs() async {',
          'DemoPrefsStore(File(p.join(dir.path, demoPrefsFileName)));',
          'DemoPrefsStore(this.file) : super.withData(_read(file));',
        ]));
  });
}

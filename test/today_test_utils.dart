// Shared setup for the Today screen tests and goldens: an in-memory database
// with a fixed clock and the mockup's sample data.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/database/schema.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/today_screen.dart';
import 'package:tortotrack/src/theme.dart';

/// "Now" for every Today test: noon, so no test depends on the real date.
final DateTime fixedNow = DateTime(2026, 12, 26, 12);
const String fixedToday = '2026-12-26';

/// Fresh in-memory database bound to [fixedNow].
///
/// The no-isolate FFI factory runs SQLite in the test isolate, so its
/// futures complete inside the widget tester's fake-async zone and
/// `pumpAndSettle` waits for queries without real timers.
AppDatabase newTestDb() {
  sqfliteFfiInit();
  return AppDatabase(
    opener: () => openAppDatabase(
        databaseFactoryFfiNoIsolate, inMemoryDatabasePath),
    clock: () => fixedNow,
  );
}

/// Weights of the mockup (Today.dc.html, `W`), the last 25 days up to
/// today; one missing day (index 21) like in the mockup.
const List<double?> mockupWeights = [
  83.2, 82.7, 83.1, 82.5, 82.9, 82.4, 82.8, 82.6, 82.1, 82.7, 82.2, 82.5, //
  81.9, 82.4, 82.2, 81.7, 82.2, 81.6, 82.0, 81.5, 81.9, null, 81.3, 81.8, //
  81.4,
];

/// Unmounts the widget tree and closes [db] from within a widget test.
///
/// Must run inside the test body: the database was used from the tester's
/// fake-async zone, and closing it from `tearDown` (real zone) never
/// completes.
Future<void> closeTestDb(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(db.close);
}

/// Writes [mockupWeights] ending on [fixedToday] and the mockup's tallies
/// (Oil 1, Nuts 1, Snacks 0).
Future<void> seedMockup(AppDatabase db) async {
  final n = mockupWeights.length;
  for (var i = 0; i < n; i++) {
    final w = mockupWeights[i];
    if (w == null) continue;
    final d = DateTime(fixedNow.year, fixedNow.month, fixedNow.day - (n - 1 - i));
    await db.upsertEntry(dateToString(d), w);
  }
  final cats = await db.getActiveCategories();
  await db.incrementTally(fixedToday, cats[0].id);
  await db.incrementTally(fixedToday, cats[1].id);
}

/// Resets the app-wide preference notifiers the Today screen listens to.
void resetPrefs() {
  useLbsNotifier.value = false;
  decimalSeparatorNotifier.value = DecimalSeparator.dot;
  goalNotifier.value = WeightGoal.lose;
}

/// Sets a 390 × 844 px view (mockup frame) for the current test.
void phoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The Today screen alone under the app theme, with the app bar of the shell
/// omitted (tests) or included via [withShellFrame] (goldens).
Widget todayApp(AppDatabase db,
    {Brightness brightness = Brightness.light,
    SuggestedLimitsOpener? onOpenSuggestedLimits,
    NewLimitsCheck? checkNewLimits}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(brightness),
    home: Scaffold(
      body: TodayScreen(
        database: db,
        clock: () => fixedNow,
        onOpenSuggestedLimits: onOpenSuggestedLimits,
        checkNewLimits: checkNewLimits,
      ),
    ),
  );
}

/// [text] with its no-break characters replaced by what the reader sees.
String visibleText(String text) =>
    text.replaceAll('\u00A0', ' ').replaceAll('\u2060', '');

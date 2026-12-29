// Click-through of the owner's daily flows on the REAL app shell (v0.6.1).
//
// No X display is available for a manual click-through, so this test does it:
// it boots AppShell with the real Today, List and Graph screens on a real
// SQLite database (sqflite FFI, in memory), real shared_preferences (mock
// initial values) and a fake clock, then taps through the app like a user.
// Every step is checked via the visible text and compared with a 390 × 844
// reference image drawn with the real fonts and icons.
//
// The reference images are kept locally, not in the repository. Without them
// only the image comparison is skipped; all other checks still run.
//
// Create them, or renew them after intended visual changes:
//   flutter test --update-goldens test/app_click_through_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/database/schema.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/about_screen.dart';
import 'package:tortotrack/pages/graph_screen.dart';
import 'package:tortotrack/pages/limits_screen.dart';
import 'package:tortotrack/pages/table_screen.dart';
import 'package:tortotrack/pages/today_screen.dart';
import 'package:tortotrack/pages/why_screen.dart';
import 'package:tortotrack/src/energy_prefs.dart';
import 'package:tortotrack/src/theme.dart';

import 'golden_fonts.dart';

/// Saturday noon: the normal daytime case.
final DateTime noon = DateTime(2026, 12, 26, 12);

/// Sunday 01:30: calendar date Dec 27, logical day still Sat Dec 26.
final DateTime night = DateTime(2026, 12, 27, 1, 30);

const _rootKey = Key('clickThroughRoot');
const _shots = 'goldens/click_through';

/// Weights for the 24 days up to yesterday (Fri Dec 25); none for today, so
/// the Today flow starts with an empty weight field like a fresh morning.
const List<double> _weights = [
  83.2, 82.7, 83.1, 82.5, 82.9, 82.4, 82.8, 82.6, 82.1, 82.7, 82.2, 82.5, //
  81.9, 82.4, 82.2, 81.7, 82.2, 81.6, 82.0, 81.5, 81.9, 81.3, 81.8, 81.4,
];

void main() {
  late AppDatabase appDb;
  late DateTime now;
  late Directory supportDir;

  setUpAll(() async {
    await loadAppFontsAndIcons();
    // Today → Suggested limits always reads the app-wide database `db`
    // (AppShell has no hook for it). Point that one at a throwaway folder
    // via the path_provider channel so the page can load in a test.
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    supportDir = Directory.systemTemp.createTempSync('tortotrack_click_');
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => supportDir.path);
  });

  tearDownAll(() => supportDir.deleteSync(recursive: true));

  setUp(() {
    now = noon;
    appDb = AppDatabase(
      opener: () =>
          openAppDatabase(databaseFactoryFfiNoIsolate, inMemoryDatabasePath),
      clock: () => now,
    );
    monthNotifier.value = DateTime(2026, 12);
  });

  /// Boots the app like `_startup` in lib/main.dart: preferences first, then
  /// MainApp's theme switch around the real AppShell.
  Future<void> boot(WidgetTester tester,
      {Map<String, Object> prefs = const {'theme': 'light'}}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues(prefs);
    final p = await SharedPreferences.getInstance();
    themeNotifier.value =
        parseThemePref(p.getString('theme'), p.getBool('darkMode'));
    goalNotifier.value = WeightGoal.lose;
    useLbsNotifier.value = p.getBool('useLbs') ?? false;
    decimalSeparatorNotifier.value = DecimalSeparator.dot;

    for (var i = 0; i < _weights.length; i++) {
      final d = DateTime(2026, 12, 25 - (_weights.length - 1 - i));
      await appDb.upsertEntry(dateToString(d), _weights[i]);
    }

    DateTime clock() => now;
    await tester.pumpWidget(RepaintBoundary(
      key: _rootKey,
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: themeNotifier,
        builder: (_, mode, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          themeMode: mode,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          home: AppShell(
            today: TodayScreen(
              database: appDb,
              clock: clock,
              onOpenSuggestedLimits: openSuggestedLimits,
            ),
            list: TableScreen(database: appDb, clock: clock),
            graph: GraphScreen(database: appDb, clock: clock),
            deleteAllData: () async {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// Closes the test database (and the app-wide one if this test opened
  /// it) from inside the test (fake-async zone).
  Future<void> shutDown(WidgetTester tester, {bool appWideDb = false}) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(appDb.close);
    if (appWideDb) await tester.runAsync(db.close);
  }

  /// Compares with the reference image. The images are not part of the public
  /// repository, so without the file only the comparison is skipped; the text
  /// checks always run. `--update-goldens` creates missing images.
  Future<void> shot(String name) async {
    final file = '$_shots/$name.png';
    final comparator = goldenFileComparator;
    if (!autoUpdateGoldenFiles &&
        comparator is LocalFileComparator &&
        !File.fromUri(comparator.basedir.resolve(file)).existsSync()) {
      return;
    }
    await expectLater(find.byKey(_rootKey), matchesGoldenFile(file));
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder tab(String label) => find.widgetWithText(Tab, label);

  Future<List<TallyCategory>> cats() => appDb.getActiveCategories();

  Color labelColor(WidgetTester tester, int id) =>
      tester.widget<Text>(find.byKey(Key('tallyLabel-$id'))).style!.color!;

  /// Plain text of the List row whose date label is [label].
  String rowText(WidgetTester tester, String label) {
    final row = find
        .ancestor(of: find.text(label), matching: find.byType(InkWell))
        .first;
    return tester
        .widgetList<RichText>(
            find.descendant(of: row, matching: find.byType(RichText)))
        .map((r) => r.text.toPlainText())
        .join(' | ');
  }

  /// Opens Suggested limits from Today. It reads the app-wide
  /// database, which creates its folder with real file I/O; that only
  /// completes outside the fake-async zone, so give it real time first.
  Future<void> openLimits(WidgetTester tester) async {
    await tester.tap(find.text('Suggested limits'));
    await tester.pump();
    // A page that is still sliding in does not count as on stage.
    final loading =
        find.byType(CircularProgressIndicator, skipOffstage: false);
    for (var i = 0;
        i < 40 && loading.evaluate().isNotEmpty || i == 0;
        i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('1 Today: enter the weight, + and −, tallies, over-limit colour',
      (tester) async {
    await boot(tester);
    expect(find.text('Sat, Dec 26'), findsOneWidget);
    expect(find.byKey(const Key('afterMidnightHint')), findsNothing);
    expect(find.text("Enter today's weight"), findsOneWidget);
    // Today keeps the chevron after each category name (E29 removed it
    // only from the List and the day sheet).
    expect(
        find.descendant(
            of: find.byType(TodayScreen),
            matching: find.byIcon(Icons.chevron_right)),
        findsNWidgets(3));
    await shot('01_today_start');

    await tap(tester, find.byKey(const Key('weightTodayEnter')));
    await tester.enterText(find.byKey(const Key('weightEntryField')), '81.4');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Save 81.40 kg'));
    await tap(tester, find.bySemanticsLabel('Raise weight by 0.05 kg'));
    expect(find.text('81.45 kg'), findsOneWidget);
    await tap(tester, find.bySemanticsLabel('Lower weight by 0.05 kg'));
    await tap(tester, find.bySemanticsLabel('Lower weight by 0.05 kg'));
    expect(find.text('81.35 kg'), findsOneWidget);
    expect((await appDb.getEntryForDate('2026-12-26'))!.weightKg, 81.35);
    await shot('02_today_weight');

    final [oil, nuts, ...] = await cats();
    await tap(tester, find.byKey(Key('tallyPlus-${oil.id}')));
    await tap(tester, find.byKey(Key('tallyPlus-${oil.id}')));
    await tap(tester, find.byKey(Key('tallyMinus-${oil.id}')));
    expect(find.text('1 of 3 × 1 tbsp'), findsOneWidget);

    await tap(tester, find.byKey(Key('tallyPlus-${nuts.id}')));
    expect(find.text('1 of 1 × 25 g'), findsOneWidget);
    expect(labelColor(tester, nuts.id), TortoColors.light.towardGoal);
    await tap(tester, find.byKey(Key('tallyPlus-${nuts.id}')));
    expect(find.text('2 of 1 × 25 g'), findsOneWidget);
    expect(labelColor(tester, nuts.id), TortoColors.light.link,
        reason: 'over the limit: label in the warning colour');
    expect(find.byType(Dialog), findsNothing);
    await shot('03_today_tallies_over_limit');

    await tap(tester, find.byKey(Key('tallyMinus-${nuts.id}')));
    expect(find.text('1 of 1 × 25 g'), findsOneWidget);
    expect(labelColor(tester, nuts.id), TortoColors.light.towardGoal);
    final saved = await appDb.getTalliesForDate('2026-12-26');
    expect({for (final t in saved) t.categoryId: t.count},
        {oil.id: 1, nuts.id: 1});
    await shutDown(tester);
  });

  testWidgets('2 List: yesterday\'s day sheet, add a tally, row updates',
      (tester) async {
    await boot(tester);
    await tap(tester, tab('List'));
    expect(find.text('Today · Sat, Dec 26'), findsOneWidget);
    // Future days are not listed, so they cannot be tapped.
    expect(find.text('Sun, Dec 27'), findsNothing);
    expect(find.textContaining('Dec 27'), findsNothing);
    expect(rowText(tester, 'Fri, Dec 25'), contains('No tallies'));
    expect(
        find.descendant(
            of: find.byType(TableScreen),
            matching: find.byIcon(Icons.chevron_right)),
        findsOneWidget,
        reason: 'E29: only the month arrow, no row chevrons');
    await shot('04_list');

    await tap(tester, find.text('Fri, Dec 25'));
    expect(
        tester.widget<Text>(find.byKey(const Key('daySheetTitle'))).data,
        'Fri, Dec 25');
    final [_, _, snacks, ...] = await cats();
    await tap(tester, find.byKey(Key('tallyPlus-${snacks.id}')));
    expect(find.text('1 of 1 × 150 kcal'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byIcon(Icons.chevron_right)),
        findsNothing,
        reason: 'E29: no chevrons in the day sheet');
    await shot('05_list_day_sheet');

    await tap(tester, find.byKey(const Key('daySheetDone')));
    expect(find.byKey(const Key('daySheetTitle')), findsNothing);
    expect(rowText(tester, 'Fri, Dec 25'), contains('Sweets 1'));
    expect((await appDb.getTalliesForDate('2026-12-25')).single.count, 1);
    expect(await appDb.getTalliesForDate('2026-12-26'), isEmpty);
    await shot('06_list_after_sheet');
    await shutDown(tester);
  });

  testWidgets('3 at 01:30: night hint, tallies land on the previous day',
      (tester) async {
    now = night;
    await boot(tester);
    expect(find.text('Sat, Dec 26'), findsOneWidget);
    expect(find.byKey(const Key('afterMidnightHint')), findsOneWidget);
    expect(find.text('After midnight — this still counts as today until 3:00'),
        findsOneWidget);
    final [oil, ...] = await cats();
    await tap(tester, find.byKey(Key('tallyPlus-${oil.id}')));
    expect(find.text('1 of 3 × 1 tbsp'), findsOneWidget);
    expect((await appDb.getTalliesForDate('2026-12-26')).single.count, 1);
    expect(await appDb.getTalliesForDate('2026-12-27'), isEmpty);
    await shot('07_today_night');

    await tap(tester, tab('List'));
    expect(rowText(tester, 'Today · Sat, Dec 26'), contains('Oil 1'));
    expect(find.textContaining('Dec 27'), findsNothing);
    await shutDown(tester);
  });

  testWidgets('4 Graph renders with data', (tester) async {
    await boot(tester);
    await tap(tester, tab('Graph'));
    expect(find.text('No data for this month.'), findsNothing);
    expect(find.text('Weight'), findsOneWidget);
    expect(find.text('Trend (EMA)'), findsOneWidget);
    await shot('08_graph');
    await shutDown(tester);
  });

  testWidgets('5 Settings sub-page resets on tab switch and on re-tap',
      (tester) async {
    await boot(tester);
    await tap(tester, tab('Settings'));
    await tap(tester, find.text('Export, share, import'));
    expect(find.text('Export tallies as CSV'), findsOneWidget);
    await shot('09_settings_export');

    await tap(tester, tab('Today'));
    expect(find.text('Sat, Dec 26'), findsOneWidget);
    await tap(tester, tab('Settings'));
    expect(find.text('Export tallies as CSV'), findsNothing);
    expect(find.text('Why it works this way'), findsOneWidget);
    await shot('10_settings_root');

    // Re-tapping the active tab also returns to the root.
    await tap(tester, find.text('Export, share, import'));
    expect(find.text('Export tallies as CSV'), findsOneWidget);
    await tap(tester, tab('Settings'));
    expect(find.text('Export tallies as CSV'), findsNothing);
    expect(find.text('Why it works this way'), findsOneWidget);
    await shutDown(tester);
  });

  testWidgets('6 Today: Suggested limits; Settings: Why, About',
      (tester) async {
    await boot(tester);
    await openLimits(tester);
    expect(find.byType(LimitsScreen), findsOneWidget);
    expect(find.text('Back to today'), findsOneWidget);
    await shot('11_limits');
    await tap(tester, find.text('Back to today'));
    expect(find.byType(LimitsScreen), findsNothing);

    await tap(tester, tab('Settings'));

    await tap(tester, find.text('Why it works this way'));
    expect(find.byType(WhyScreen), findsOneWidget);
    await shot('12_why');
    await tap(tester, find.text('Back to settings'));

    await tap(tester, find.text('About this app'));
    expect(find.byType(AboutScreen), findsOneWidget);
    expect(find.text("Logo: CosmicMara (drawn by the app's owner)"),
        findsOneWidget);
    expect(find.text('Your data never leaves your phone.'), findsOneWidget);
    expect(
        tester.widget<Switch>(find.byKey(const Key('updateAutoSwitch'))).value,
        isFalse,
        reason: 'update check is opt-in (off by default)');
    await shot('13_about');
    await shutDown(tester, appWideDb: true);
  });

  testWidgets('6b a daily use typed just before leaving the page is kept',
      (tester) async {
    await boot(tester, prefs: {
      EnergyPrefs.keyMeasuredKcal: 2000.0,
      EnergyPrefs.keyMeasuredWeightKg: 90.0,
    });
    final prefs = await SharedPreferences.getInstance();
    for (final (other, typed) in [
      ('link', '2300'),
      ('system back', '2500'),
    ]) {
      await openLimits(tester);
      await tester.enterText(find.byKey(const Key('kcalField')), typed);
      await tester.pumpAndSettle();
      // Already selected, so it changes nothing; the field keeps the focus.
      await tap(tester, find.text('My value'));
      expect(prefs.getDouble(EnergyPrefs.keyMeasuredKcal),
          isNot(double.parse(typed)));
      if (other == 'system back') {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      } else {
        await tap(tester, find.text('Back to today'));
      }
      expect(find.byType(LimitsScreen), findsNothing);
      expect(prefs.getDouble(EnergyPrefs.keyMeasuredKcal), double.parse(typed),
          reason: other);
    }
    await shutDown(tester, appWideDb: true);
  });

  testWidgets('7 dark theme switch, then Today', (tester) async {
    await boot(tester);
    await tap(tester, tab('Settings'));
    expect(find.text('Light'), findsOneWidget);
    await tap(tester, find.text('Appearance'));
    await tap(tester, find.text('Dark').last);
    expect(themeNotifier.value, ThemeMode.dark);
    expect((await SharedPreferences.getInstance()).getString('theme'), 'dark');
    await shot('14_settings_dark');

    await tap(tester, tab('Today'));
    final ctx = tester.element(find.byType(TodayScreen));
    expect(Theme.of(ctx).brightness, Brightness.dark);
    expect(find.text('Sat, Dec 26'), findsOneWidget);
    await shot('15_today_dark');
    await shutDown(tester);
  });
}

// Today's weight on the Today screen (design F, 0.7.2): the yellow area, the
// sheet with the phone's keyboard, the card with − and +, Remove and Undo.
// The automatic decimal point itself: weight_input_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' hide testWidgets;
import 'package:flutter_test/flutter_test.dart' as flutter_test;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/database/schema.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/today_screen.dart';
import 'package:tortotrack/src/theme.dart';
import 'package:tortotrack/widgets/step_button.dart';
import 'package:tortotrack/widgets/tally_row.dart';
import 'package:tortotrack/widgets/weight_entry_sheet.dart';
import 'package:tortotrack/widgets/weight_today_card.dart';
import 'package:tortotrack/widgets/weight_today_panel.dart';

import 'golden_fonts.dart';
import 'today_test_utils.dart';

/// Works until [broken] is set; from then on nothing can be written.
class _BreakableDb extends AppDatabase {
  _BreakableDb()
      : super(
          opener: () => openAppDatabase(
              databaseFactoryFfiNoIsolate, inMemoryDatabasePath),
          clock: () => fixedNow,
        );

  bool broken = false;

  @override
  Future<void> upsertEntry(String date, double weightKg) async {
    if (broken) throw Exception('disk full');
    await super.upsertEntry(date, weightKg);
  }

  @override
  Future<void> deleteEntry(String date) async {
    if (broken) throw Exception('disk full');
    await super.deleteEntry(date);
  }
}

void main() {
  late AppDatabase db;

  setUpAll(loadAppFonts);
  setUp(() {
    resetPrefs();
    SharedPreferences.setMockInitialValues({});
    db = newTestDb();
  });
  tearDown(resetPrefs);

  // Everything here must work on the phone and in the Linux app.
  void testWidgets(String description, WidgetTesterCallback body) =>
      flutter_test.testWidgets(description, (tester) async {
        await body(tester);
        await closeTestDb(tester, db);
      },
          variant: const TargetPlatformVariant(
              {TargetPlatform.android, TargetPlatform.linux}));

  final area = find.byKey(const Key('weightTodayEnter'));
  final number = find.byKey(const Key('weightTodayNumber'));
  final field = find.byKey(const Key('weightEntryField'));
  final save = find.byKey(const Key('weightEntrySave'));
  final remove = find.byKey(const Key('weightEntryRemove'));
  final close = find.byKey(const Key('weightSheetClose'));
  final hint = find.byKey(const Key('weightEntryHint'));
  final sheet = find.byType(WeightEntrySheet);
  /// The number on the card (the turtle may show the same one).
  Finder shown(String text) => find.descendant(
      of: find.byType(WeightTodayPanel), matching: find.text(text));
  Finder step(String verb) => find.byWidgetPredicate((w) =>
      w is StepButton && w.semanticLabel.startsWith('$verb weight by'));
  final plus = step('Raise');
  final minus = step('Lower');

  Future<void> pumpToday(WidgetTester tester,
      {Brightness brightness = Brightness.light}) async {
    phoneView(tester);
    await tester.pumpWidget(todayApp(db, brightness: brightness));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  TextEditingValue value(WidgetTester tester) =>
      tester.widget<TextField>(field).controller!.value;

  /// Types like a phone keyboard: one key after the other at the cursor.
  Future<void> type(WidgetTester tester, String keys) async {
    for (final key in keys.split('')) {
      final v = value(tester);
      final s = v.selection;
      tester.testTextInput.updateEditingValue(TextEditingValue(
        text: v.text.replaceRange(s.start, s.end, key),
        selection: TextSelection.collapsed(offset: s.start + 1),
      ));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> done(WidgetTester tester) async {
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<double?> stored([String day = fixedToday]) async =>
      (await db.getEntryForDate(day))?.weightKg;

  /// Eight days at [kg] up to yesterday: the trend is [kg].
  Future<void> trendOf(double kg) async {
    for (var d = 18; d <= 25; d++) {
      await db.upsertEntry('2026-12-$d', kg);
    }
  }

  bool saveEnabled(WidgetTester tester) =>
      tester.widget<InkWell>(save).onTap != null;

  group('entering', () {
    testWidgets('area, sheet, 8045, Save, bar', (tester) async {
      await trendOf(80.3);
      await pumpToday(tester);
      expect(find.text("Enter today's weight"), findsOneWidget);
      expect(find.text('Weight today'), findsNothing);
      expect(find.byType(StepButton), findsNWidgets(6)); // tallies only

      await tap(tester, area);
      expect(find.text("Today's weight"), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      expect(remove, findsNothing);
      // The system's numeric keyboard, at once.
      expect(tester.testTextInput.isVisible, isTrue);
      expect(tester.testTextInput.setClientArgs!['inputType'],
          containsPair('name', 'TextInputType.number'));
      expect(tester.testTextInput.setClientArgs!['inputType'],
          containsPair('decimal', true));
      expect(tester.testTextInput.setClientArgs!['inputAction'],
          'TextInputAction.done');

      await type(tester, '8045');
      expect(value(tester).text, '80.45');
      expect(value(tester).selection, const TextSelection.collapsed(offset: 5));
      expect(find.text('Save 80.45 kg'), findsOneWidget);
      expect(await stored(), isNull, reason: 'nothing before Save');
      await tap(tester, save);
      expect(sheet, findsNothing);
      expect(await stored(), 80.45);
      expect(shown('80.45 kg'), findsOneWidget);
      expect(find.text('Weight today'), findsOneWidget);
      expect(area, findsNothing);
      expect(find.text('Saved 80.45 kg'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      // The bar goes by itself.
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
      expect(await stored(), 80.45);
    });

    testWidgets("the keyboard's Done saves too", (tester) async {
      await pumpToday(tester);
      await tap(tester, area);
      await type(tester, '100,5');
      expect(find.text('Save 100.50 kg'), findsOneWidget);
      await done(tester);
      expect(sheet, findsNothing);
      expect(await stored(), 100.5);
    });

    testWidgets('Done on nothing or on an impossible value changes nothing',
        (tester) async {
      await pumpToday(tester);
      await tap(tester, area);
      await done(tester);
      expect(sheet, findsOneWidget);
      expect(hint, findsNothing);
      await type(tester, '8');
      expect(hint, findsNothing);
      await done(tester);
      expect(sheet, findsOneWidget);
      expect(find.text('Enter 20.00 to 500.00 kg'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      await type(tester, '0'); // goes on typing: the hint is gone
      expect(hint, findsNothing);
      expect(find.text('Save 80.00 kg'), findsOneWidget);
      expect(await stored(), isNull);
    });

    testWidgets('800.45 stays, Save is off, the hint names the range',
        (tester) async {
      await trendOf(80);
      await pumpToday(tester);
      await tap(tester, area);
      await type(tester, '800.45');
      expect(value(tester).text, '800.45');
      expect(saveEnabled(tester), isFalse);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Enter 20.00 to 500.00 kg'), findsOneWidget);
      await tester.tap(save);
      await done(tester);
      expect(sheet, findsOneWidget);
      expect(await stored(), isNull);
    });

    testWidgets('a value far from the trend asks, but can be saved',
        (tester) async {
      await trendOf(80.3);
      await pumpToday(tester);
      await tap(tester, area);
      final before = tester.getRect(save);
      await type(tester, '8405');
      expect(find.text('3.75 kg above trend. Correct?'), findsOneWidget);
      expect(tester.getRect(save), before, reason: 'nothing moves');
      await tap(tester, save);
      expect(await stored(), 84.05);
    });

    testWidgets('first day ever', (tester) async {
      await pumpToday(tester);
      await tap(tester, area);
      await type(tester, '4530');
      expect(find.text('453.00 kg. Correct?'), findsOneWidget);
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      expect(remove, findsNothing, reason: 'there is nothing to remove');
      await type(tester, '8045');
      expect(hint, findsNothing);
      await tap(tester, save);
      expect(await stored(), 80.45);
      expect(find.text('Starting weight'), findsOneWidget);
      // Own weight is no trend to compare a correction with.
      await tap(tester, number);
      await type(tester, '9045');
      expect(value(tester).text, '90.45');
      expect(hint, findsNothing);
    });

    testWidgets('lbs with comma: same steps, stored in kg', (tester) async {
      useLbsNotifier.value = true;
      decimalSeparatorNotifier.value = DecimalSeparator.comma;
      await trendOf(80.3); // 177.03 lbs
      await pumpToday(tester);
      await tap(tester, area);
      await type(tester, '17735');
      expect(value(tester).text, '177,35');
      await tap(tester, save);
      expect(find.text('Saved 177,35 lbs'), findsOneWidget);
      expect(await stored(), closeTo(177.35 / kLbsPerKg, 1e-9));
      await tap(tester, plus);
      expect(shown('177,40 lbs'), findsOneWidget);
      expect(await stored(), closeTo(177.40 / kLbsPerKg, 1e-9));
      await tap(tester, number);
      expect(value(tester).text, '177,40');
      await type(tester, '184.5');
      expect(value(tester).text, '184,5');
      expect(hint, findsOneWidget);
    });
  });

  group('changing', () {
    testWidgets('− and + save at once, without a bar', (tester) async {
      await db.upsertEntry(fixedToday, 79.95);
      await pumpToday(tester);
      for (var i = 0; i < 7; i++) {
        await tester.tap(plus); // quick taps, no waiting
      }
      await tester.pumpAndSettle();
      expect(await stored(), 80.3); // exact, not 80.29999…
      expect(shown('80.30 kg'), findsOneWidget);
      await tap(tester, minus);
      expect(await stored(), 80.25);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('− and + stop at the limits', (tester) async {
      await db.upsertEntry(fixedToday, 499.97);
      await pumpToday(tester);
      expect(tester.widget<StepButton>(plus).onPressed, isNull);
      await tap(tester, minus);
      expect(await stored(), 499.92);
      expect(tester.widget<StepButton>(plus).onPressed, isNotNull);
      await db.upsertEntry(fixedToday, 20);
      await tester.pumpAndSettle();
      expect(tester.widget<StepButton>(minus).onPressed, isNull);
    });

    testWidgets('two quick taps do not get past the limit', (tester) async {
      await db.upsertEntry(fixedToday, 499.93);
      await pumpToday(tester);
      await tester.tap(plus);
      await tester.tap(plus); // before the button is drawn as disabled
      await tester.pumpAndSettle();
      expect(await stored(), 499.98);
    });

    testWidgets('the number opens the sheet with everything marked',
        (tester) async {
      await db.upsertEntry(fixedToday, 81.4);
      await pumpToday(tester);
      await tap(tester, number);
      expect(value(tester).text, '81.40');
      expect(value(tester).selection,
          const TextSelection(baseOffset: 0, extentOffset: 5));
      expect(find.text('Save 81.40 kg'), findsOneWidget);
      await type(tester, '7');
      expect(value(tester).text, '7');
    });

    testWidgets('saving the same value writes nothing and shows no bar',
        (tester) async {
      await db.upsertEntry(fixedToday, 80.4537); // e.g. from an import
      await pumpToday(tester);
      await tap(tester, number);
      await tap(tester, save);
      expect(sheet, findsNothing);
      expect(await stored(), 80.4537);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('follows the settings and the List', (tester) async {
      await db.upsertEntry(fixedToday, 80.25);
      await pumpToday(tester);
      decimalSeparatorNotifier.value = DecimalSeparator.comma;
      await tester.pumpAndSettle();
      expect(shown('80,25 kg'), findsOneWidget);
      useLbsNotifier.value = true;
      await tester.pumpAndSettle();
      expect(shown('176,92 lbs'), findsOneWidget);
      await tap(tester, plus);
      await db.upsertEntry(fixedToday, 90);
      await tester.pumpAndSettle();
      expect(shown('198,42 lbs'), findsOneWidget);
      await db.deleteEntry(fixedToday);
      await tester.pumpAndSettle();
      expect(area, findsOneWidget);
    });

    testWidgets('a failing step shows the stored value again', (tester) async {
      phoneView(tester);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: WeightTodayPanel(
            kg: 81.4,
            loaded: true,
            useLbs: false,
            separator: DecimalSeparator.dot,
            onEdit: (_) {},
            onSave: (_) async => throw Exception('disk full'),
          ),
        ),
      ));
      await tap(tester, find.bySemanticsLabel('Raise weight by 0.05 kg'));
      expect(find.text(weightNotChangedText), findsOneWidget);
      expect(shown('81.40 kg'), findsOneWidget);
    });

    testWidgets('never shows the yellow area before the weight is loaded',
        (tester) async {
      await db.upsertEntry(fixedToday, 81.4);
      phoneView(tester);
      await tester.pumpWidget(todayApp(db));
      expect(area, findsNothing);
      final height = tester.getSize(find.byType(WeightTodayPanel)).height;
      await tester.pumpAndSettle();
      expect(number, findsOneWidget);
      expect(tester.getSize(find.byType(WeightTodayPanel)).height, height);
    });
  });

  group('Undo', () {
    testWidgets('of a first weight brings the yellow area back',
        (tester) async {
      await pumpToday(tester);
      await tap(tester, area);
      await type(tester, '8045');
      await tap(tester, save);
      await tap(tester, find.text('Undo'));
      expect(await stored(), isNull);
      expect(area, findsOneWidget);
    });

    testWidgets('of a change restores the exact earlier value',
        (tester) async {
      await db.upsertEntry(fixedToday, 80.4537);
      await pumpToday(tester);
      await tap(tester, number);
      await type(tester, '8145');
      await tap(tester, save);
      expect(await stored(), 81.45);
      await tap(tester, find.text('Undo'));
      expect(await stored(), 80.4537);
    });

    testWidgets('is gone after − or +, and never overwrites a later change',
        (tester) async {
      await pumpToday(tester);
      await tap(tester, area);
      await type(tester, '8045');
      await tap(tester, save);
      await tap(tester, plus);
      expect(find.text('Undo'), findsNothing);

      await tap(tester, number);
      await type(tester, '8145');
      await tap(tester, save);
      await db.upsertEntry(fixedToday, 79); // in the List's day sheet
      await tester.pumpAndSettle();
      await tap(tester, find.text('Undo'));
      expect(await stored(), 79);
    });
  });

  group('removing', () {
    testWidgets('empty field: Remove weight, tallies stay, Undo',
        (tester) async {
      await seedMockup(db);
      await db.upsertEntry(fixedToday, 81.4321);
      final tallies = [
        for (final t in await db.getTalliesForDate(fixedToday))
          (t.categoryId, t.count, t.limitAtDay, t.kindAtDay),
      ];
      expect(tallies, hasLength(2));
      Future<void> talliesUnchanged() async => expect([
            for (final t in await db.getTalliesForDate(fixedToday))
              (t.categoryId, t.count, t.limitAtDay, t.kindAtDay),
          ], tallies);

      await pumpToday(tester);
      await tap(tester, number);
      expect(remove, findsNothing);
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      expect(save, findsNothing);
      expect(find.text('Remove weight'), findsOneWidget);

      await done(tester); // never removes
      expect(sheet, findsOneWidget);
      expect(await stored(), 81.4321);

      await tap(tester, remove);
      expect(sheet, findsNothing);
      expect(await stored(), isNull);
      expect(await stored('2026-12-25'), isNotNull);
      expect(area, findsOneWidget);
      expect(find.text('Weight removed'), findsOneWidget);
      await talliesUnchanged();

      await tap(tester, find.text('Undo'));
      expect(await stored(), 81.4321);
      expect(number, findsOneWidget);
      await talliesUnchanged();
    });

    testWidgets('typing again brings Save back', (tester) async {
      await db.upsertEntry(fixedToday, 81.4);
      await pumpToday(tester);
      await tap(tester, number);
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      await type(tester, '82');
      expect(remove, findsNothing);
      expect(find.text('Save 82.00 kg'), findsOneWidget);
    });
  });

  group('a failing database shows a message and changes nothing:', () {
    const message = 'Could not change the weight. Please try again.';
    late _BreakableDb breakable;
    setUp(() => db = breakable = _BreakableDb());

    testWidgets('Save', (tester) async {
      await db.upsertEntry(fixedToday, 81.4);
      await pumpToday(tester);
      await tap(tester, number);
      await type(tester, '8245');
      breakable.broken = true;
      await tap(tester, save);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
      expect(await stored(), 81.4);
      expect(shown('81.40 kg'), findsOneWidget);
    });

    testWidgets('Remove', (tester) async {
      await db.upsertEntry(fixedToday, 81.4);
      await pumpToday(tester);
      await tap(tester, number);
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      breakable.broken = true;
      await tap(tester, remove);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
      expect(await stored(), 81.4);
      expect(shown('81.40 kg'), findsOneWidget);
    });

    testWidgets('Undo of a change', (tester) async {
      await db.upsertEntry(fixedToday, 81.4);
      await pumpToday(tester);
      await tap(tester, number);
      await type(tester, '8245');
      await tap(tester, save);
      breakable.broken = true;
      await tap(tester, find.text('Undo'));
      expect(find.text(message), findsOneWidget);
      expect(await stored(), 82.45);
      expect(shown('82.45 kg'), findsOneWidget);
    });

    testWidgets('Undo of a first weight', (tester) async {
      await pumpToday(tester);
      await tap(tester, area);
      await type(tester, '8245');
      await tap(tester, save);
      breakable.broken = true;
      await tap(tester, find.text('Undo'));
      expect(find.text(message), findsOneWidget);
      expect(await stored(), 82.45);
      expect(shown('82.45 kg'), findsOneWidget);
    });

    testWidgets('Undo of Remove', (tester) async {
      await db.upsertEntry(fixedToday, 81.4);
      await pumpToday(tester);
      await tap(tester, number);
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      await tap(tester, remove);
      breakable.broken = true;
      await tap(tester, find.text('Undo'));
      expect(find.text(message), findsOneWidget);
      expect(await stored(), isNull);
      expect(area, findsOneWidget);
    });
  });

  testWidgets('"Delete all data" leaves no Undo that brings a weight back',
      (tester) async {
    await seedMockup(db);
    phoneView(tester);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: AppShell(
        today: TodayScreen(
          database: db,
          clock: () => fixedNow,
          checkNewLimits: () async => false,
        ),
        list: const SizedBox(),
        graph: const SizedBox(),
        deleteAllData: () => db.deleteAllData(),
      ),
    ));
    await tester.pumpAndSettle();
    await tap(tester, number);
    await tester.enterText(field, '');
    await tester.pumpAndSettle();
    await tap(tester, remove);
    await tap(tester, find.widgetWithText(Tab, 'Settings'));
    final deleteAll = find.text('Delete all data');
    await tester.scrollUntilVisible(deleteAll, 200,
        scrollable: find.byType(Scrollable).last);
    await tap(tester, deleteAll);
    expect(find.text('Undo'), findsOneWidget, reason: 'the bar is still open');
    await tap(tester, find.text('Delete all'));
    expect(find.text('Undo'), findsNothing);
    expect(find.text('Weight removed'), findsNothing);
    expect(find.text('All data deleted.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
    expect(await db.getAllEntries(), isEmpty);
    expect(await db.getTalliesForDate(fixedToday), isEmpty);
  });

  group('closing never saves or removes', () {
    for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
      ('X', (t) => t.tap(close)),
      ('back', (t) => t.binding.handlePopRoute()),
      ('Escape', (t) => t.sendKeyEvent(LogicalKeyboardKey.escape)),
      ('a tap outside', (t) => t.tapAt(const Offset(195, 60))),
    ]) {
      for (final typed in ['90', '']) {
        testWidgets('$how with ${typed.isEmpty ? 'nothing' : typed}',
            (tester) async {
          await db.upsertEntry(fixedToday, 81.4);
          await pumpToday(tester);
          await tap(tester, number);
          await tester.enterText(field, typed);
          await tester.pumpAndSettle();
          await leave(tester);
          await tester.pumpAndSettle();
          expect(sheet, findsNothing);
          expect(await stored(), 81.4);
          expect(find.byType(SnackBar), findsNothing);
          await tap(tester, number); // and it opens again, as stored
          expect(value(tester).text, '81.40');
        });
      }
    }

    testWidgets('losing the focus keeps the sheet and saves nothing',
        (tester) async {
      await db.upsertEntry(fixedToday, 81.4);
      await pumpToday(tester);
      await tap(tester, number);
      await tester.enterText(field, '90');
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      expect(value(tester).text, '90');
      expect(await stored(), 81.4);
      // A tap beside the number opens the keyboard again.
      tester.testTextInput.hide();
      await tester.tapAt(
          tester.getCenter(find.descendant(of: sheet, matching: find.text('kg'))));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      tester.testTextInput.hide(); // like the back gesture: focus stays
      await tester.tapAt(
          tester.getCenter(find.descendant(of: sheet, matching: find.text('kg'))));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
    });
  });

  testWidgets('double taps open one sheet and never close the page below',
      (tester) async {
    await pumpToday(tester);
    await tester.tap(area);
    await tester.tap(area, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
    await type(tester, '8045');
    await tester.tap(save);
    await tester.tap(save, warnIfMissed: false);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(TodayScreen), findsOneWidget);
    expect(await stored(), 80.45);
  });

  for (final removing in [false, true]) {
    testWidgets(
        '03:00 passes while the sheet is open: '
        '${removing ? 'removed from' : 'saved to'} the day it was opened on, '
        'also by Undo', (tester) async {
      var now = DateTime(2026, 12, 27, 2, 59);
      await db.upsertEntry(fixedToday, 81.4);
      phoneView(tester);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: TodayScreen(database: db, clock: () => now)),
      ));
      await tester.pumpAndSettle();
      await tap(tester, number);
      now = DateTime(2026, 12, 27, 3, 0, 1);
      await tester.pump(const Duration(minutes: 2));
      await tester.pumpAndSettle();
      expect(find.text('Sun, Dec 27'), findsOneWidget);
      if (removing) {
        await tester.enterText(field, '');
        await tester.pumpAndSettle();
        await tap(tester, remove);
      } else {
        await type(tester, '8045');
        await tap(tester, save);
      }
      expect(await stored(), removing ? null : 80.45);
      expect(await stored('2026-12-27'), isNull);
      expect(area, findsOneWidget, reason: 'the new day has no weight yet');
      await tap(tester, find.text('Undo'));
      expect(await stored(), 81.4);
      expect(await stored('2026-12-27'), isNull);
    });
  }

  group('layout', () {
    for (final (width, scale) in [
      (390.0, 1.0),
      (320.0, 1.0),
      (390.0, 1.3),
      (320.0, 2.0),
      (411.0, 2.0),
    ]) {
      testWidgets('same height before and after: $width dp, text x$scale',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await trendOf(81.4);
        await tester.pumpWidget(todayApp(db));
        await tester.pumpAndSettle();
        final panel = find.byType(WeightTodayPanel);
        final empty = tester.getRect(panel);
        final row = tester.getRect(find.byType(TallyRow).first);
        if (scale == 1) expect(empty.height, WeightTodayPanel.minHeight);
        await db.upsertEntry(fixedToday, 81.4);
        await tester.pumpAndSettle();
        expect(number, findsOneWidget);
        expect(tester.getRect(panel), empty);
        expect(tester.getRect(find.byType(TallyRow).first), row);
        expect(tester.takeException(), isNull);
      });
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('320 x 640 dp with keyboard: Save above it, text x$scale',
          (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await trendOf(80.3);
        await tester.pumpWidget(todayApp(db));
        await tester.pumpAndSettle();
        await tester.ensureVisible(area);
        await tester.pumpAndSettle();
        await tester.tap(area);
        tester.view.viewInsets = const FakeViewPadding(bottom: 290);
        tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
        tester.view.padding = const FakeViewPadding(top: 24);
        await tester.pumpAndSettle();
        await type(tester, '8405');
        expect(tester.takeException(), isNull);
        expect(tester.getRect(save).bottom, 640 - 290 - 12);
        expect(save.hitTestable(), findsOneWidget);
        expect(hint.hitTestable(), findsOneWidget);
        expect(tester.getRect(hint).bottom,
            lessThanOrEqualTo(tester.getRect(save).top));
        expect(field.hitTestable(), findsOneWidget);
        // With large text the title may be scrolled away, not lost.
        await tester.ensureVisible(close);
        await tester.pumpAndSettle();
        await tap(tester, close);
        expect(sheet, findsNothing);
      });
    }

    testWidgets('the sheet covers the weight area instead of cutting it',
        (tester) async {
      await pumpToday(tester);
      final top = tester.getRect(area).top;
      await tester.tap(area);
      double sheetTop() => tester.getRect(find.byType(BottomSheet)).top;
      // The edge would be 20 dp below the top of the area.
      tester.view.viewInsets =
          FakeViewPadding(bottom: 844 - (top + 20) - 216);
      await tester.pumpAndSettle();
      expect(sheetTop(), moreOrLessEquals(top, epsilon: 0.6));
      // A keyboard so low that the sheet ends below the area: no extra room.
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(sheetTop(), moreOrLessEquals(844 - 216, epsilon: 0.6));
    });

    for (final unit in ['kg', 'lbs']) {
      testWidgets('number and $unit in the field on one baseline',
          (tester) async {
        useLbsNotifier.value = unit == 'lbs';
        await db.upsertEntry(fixedToday, 80);
        await pumpToday(tester);
        await tap(tester, number);
        double baseline(Finder f) {
          final box = tester.renderObject<RenderBox>(f);
          return box
              .localToGlobal(Offset(
                  0,
                  box.getDryBaseline(
                      box.constraints, TextBaseline.alphabetic)!))
              .dy;
        }

        expect(
            baseline(find.descendant(
                of: field,
                matching: find.byWidgetPredicate(
                    (w) => w.runtimeType.toString() == '_Editable'))),
            moreOrLessEquals(
                baseline(find.descendant(
                    of: find.descendant(of: sheet, matching: find.text(unit)),
                    matching: find.byType(RichText))),
                epsilon: 0.01));
      });
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('− and + are drawn 14 dp wide in the centre, text x$scale',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await db.upsertEntry(fixedToday, 81.4);
        await pumpToday(tester);
        // Paint keeps 32 bits: 2.2 comes back as 2.200000047683716.
        final stroke = (Paint()..strokeWidth = 2.2).strokeWidth;
        for (final button in [minus, plus]) {
          final glyph =
              find.descendant(of: button, matching: find.byType(StepGlyph));
          expect(tester.getSize(glyph), const Size.square(14));
          expect(tester.getCenter(glyph), tester.getCenter(button));
          // Round ends: with half the stroke added on each side, 14 dp.
          final lines = paints
            ..line(
                p1: const Offset(1.1, 7),
                p2: const Offset(12.9, 7),
                strokeWidth: stroke);
          if (button == plus) {
            lines.line(
                p1: const Offset(7, 1.1),
                p2: const Offset(7, 12.9),
                strokeWidth: stroke);
          }
          expect(
              tester.renderObject(
                  find.descendant(of: glyph, matching: find.byType(CustomPaint))),
              lines);
          expect(
              tester.renderObject(
                  find.descendant(of: glyph, matching: find.byType(CustomPaint))),
              paintsExactlyCountTimes(#drawLine, button == plus ? 2 : 1));
          expect(find.descendant(of: button, matching: find.byType(Text)),
              findsNothing);
        }
        // The tally buttons keep their text glyphs.
        expect(
            find.descendant(
                of: find.byType(TallyRow), matching: find.byType(StepGlyph)),
            findsNothing);
        expect(
            find.descendant(
                of: find.byType(TallyRow),
                matching: find.widgetWithText(StepButton, '+')),
            findsNWidgets(3));
      });
    }

    testWidgets('− and + have an outline only in dark mode', (tester) async {
      await db.upsertEntry(fixedToday, 81.4);
      await pumpToday(tester);
      expect(tester.widget<StepButton>(plus).outline, isNull);
      await pumpToday(tester, brightness: Brightness.dark);
      expect(tester.widget<StepButton>(plus).outline, TortoColors.dark.outline);
      expect(tester.widget<StepButton>(minus).outline, TortoColors.dark.outline);
    });
  });

  group('screen reader and keyboard', () {
    testWidgets('labels; nothing behind the open sheet', (tester) async {
      final handle = tester.ensureSemantics();
      await trendOf(80.3);
      await pumpToday(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      expect(find.semantics.byLabel('Oil and spreads: add tally'),
          findsOneWidget);
      expect(
          tester.getSemantics(find.bySemanticsLabel("Enter today's weight")),
          isSemantics(isButton: true, hasTapAction: true));
      await tap(tester, area);
      for (final behind in [
        "Enter today's weight",
        'Suggested limits',
        'Oil and spreads: add tally',
      ]) {
        expect(find.semantics.byLabel(behind), findsNothing);
      }
      expect(find.bySemanticsLabel("Today's weight in kg"), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel('Close')),
          isSemantics(isButton: true, hasTapAction: true));
      expect(
          tester.getSemantics(find.bySemanticsLabel('Save')),
          isSemantics(
              isButton: true,
              hasEnabledState: true,
              isEnabled: false,
              hasTapAction: false));
      await type(tester, '8405');
      expect(
          tester.getSemantics(
              find.bySemanticsLabel('3.75 kg above trend. Correct?')),
          isSemantics(isLiveRegion: true));
      expect(tester.getSemantics(find.bySemanticsLabel('Save 84.05 kg')),
          isSemantics(isButton: true, isEnabled: true, hasTapAction: true));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tap(tester, save);
      expect(
          tester.getSemantics(
              find.bySemanticsLabel('Weight today 84.05 kg. Edit')),
          isSemantics(isButton: true, hasTapAction: true, onTapHint: 'edit'));
      expect(find.bySemanticsLabel('Lower weight by 0.05 kg'), findsOneWidget);
      expect(find.bySemanticsLabel('Raise weight by 0.05 kg'), findsOneWidget);
      await tap(tester, number);
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      expect(tester.getSemantics(find.bySemanticsLabel('Remove weight')),
          isSemantics(isButton: true, isEnabled: true, hasTapAction: true));
      handle.dispose();
    });

    // A screen reader speaks a live region when its label changes or when it
    // becomes one. Same node, label and flag: silence.
    testWidgets('− and + announce the new weight, a tally tap does not',
        (tester) async {
      final handle = tester.ensureSemantics();
      await db.upsertEntry(fixedToday, 81.4);
      await pumpToday(tester);
      SemanticsNode node(String weight) => tester
          .getSemantics(find.bySemanticsLabel('Weight today $weight kg. Edit'));
      expect(node('81.40'), isSemantics(isLiveRegion: false),
          reason: 'silent when the page opens');
      final id = node('81.40').id;

      await tap(tester, plus);
      expect(node('81.45'), isSemantics(isLiveRegion: true));
      expect(node('81.45').id, id);
      await tap(tester, find.byKey(const Key('tallyPlus-1')));
      expect(node('81.45'), isSemantics(isLiveRegion: true));
      expect(node('81.45').id, id);
      expect(find.semantics.byFlag(SemanticsFlag.isLiveRegion), findsOneWidget);
      await tap(tester, minus);
      expect(node('81.40'), isSemantics(isLiveRegion: true));
      expect(node('81.40').id, id);
      handle.dispose();
    });

    testWidgets('Tab stays inside the open sheet', (tester) async {
      await pumpToday(tester);
      await tap(tester, area);
      await type(tester, '8045');
      final seen = <Key?>{};
      for (var i = 0; i < 8; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final context = FocusManager.instance.primaryFocus!.context!;
        expect(context.findAncestorWidgetOfExactType<WeightEntrySheet>(),
            isNotNull);
        seen.add(context.findAncestorWidgetOfExactType<InkWell>()?.key);
      }
      expect(seen, containsAll([close, save].map(
          (f) => tester.widget<InkWell>(f).key)));
    });

    testWidgets('the area opens with Enter and shows its focus',
        (tester) async {
      await pumpToday(tester);
      Border? frame() => (tester
              .widget<DecoratedBox>(find
                  .descendant(of: area, matching: find.byType(DecoratedBox))
                  .first)
              .decoration as BoxDecoration)
          .border as Border?;
      expect(frame(), isNull);
      for (var i = 0; i < 10 && frame() == null; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(frame(), isNotNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
    });
  });

  test('the reference for hints leaves out a first weight of today', () {
    double? reference(Map<String, double> kg) => computeTodayTrend([
          for (final MapEntry(:key, :value) in kg.entries)
            WeightEntry(date: key, weightKg: value),
        ], fixedToday)
            .referenceKg;
    expect(reference({}), isNull);
    expect(reference({fixedToday: 82}), isNull);
    expect(reference({'2026-12-25': 82}), 82);
    expect(reference({'2026-12-25': 82, fixedToday: 83}), closeTo(82.1, 1e-9));
    // Started again today after a long break.
    expect(reference({'2026-12-01': 82, fixedToday: 90}), isNull);
  });
}

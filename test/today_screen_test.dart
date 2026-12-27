import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_test/flutter_test.dart' as flutter_test;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/limits_screen.dart';
import 'package:tortotrack/src/energy_prefs.dart';
import 'package:tortotrack/pages/today_screen.dart';
import 'package:tortotrack/src/theme.dart';
import 'package:tortotrack/widgets/category_sheet.dart';
import 'package:tortotrack/widgets/step_button.dart';
import 'package:tortotrack/widgets/tally_row.dart';
import 'package:tortotrack/widgets/turtle_shell.dart';
import 'package:tortotrack/widgets/weight_today_card.dart';

import 'golden_fonts.dart';
import 'today_test_utils.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    resetPrefs();
    SharedPreferences.setMockInitialValues({});
    db = newTestDb();
  });
  tearDown(resetPrefs);

  // Widget tests close the database inside the test (see closeTestDb);
  // closing it in tearDown, outside the fake-async zone, would hang.
  void testWidgets(String description, WidgetTesterCallback body) =>
      flutter_test.testWidgets(description, (tester) async {
        await body(tester);
        await closeTestDb(tester, db);
      });

  Future<void> pumpToday(WidgetTester tester,
      {SuggestedLimitsOpener? onOpenSuggestedLimits,
      NewLimitsCheck? checkNewLimits}) async {
    phoneView(tester);
    await tester.pumpWidget(todayApp(db,
        onOpenSuggestedLimits: onOpenSuggestedLimits,
        checkNewLimits: checkNewLimits));
    await tester.pumpAndSettle();
  }

  Future<TallyCategory> cat(int i) async =>
      (await db.getActiveCategories())[i];

  Color labelColor(WidgetTester tester, int id) =>
      tester.widget<Text>(find.byKey(Key('tallyLabel-$id'))).style!.color!;

  String fieldText(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(const Key('weightTodayField')))
      .controller!
      .text;

  group('tallies', () {
    testWidgets('+ adds, − removes, never below 0', (tester) async {
      await pumpToday(tester);
      final oil = await cat(0);
      expect(find.text('0 of 3 × 1 tbsp'), findsOneWidget);

      await tester.tap(find.byKey(Key('tallyPlus-${oil.id}')));
      await tester.pumpAndSettle();
      expect(find.text('1 of 3 × 1 tbsp'), findsOneWidget);

      await tester.tap(find.byKey(Key('tallyMinus-${oil.id}')));
      await tester.pumpAndSettle();
      expect(find.text('0 of 3 × 1 tbsp'), findsOneWidget);

      // At 0 the − button is disabled and a tap changes nothing.
      expect(
          tester
              .widget<StepButton>(find.byKey(Key('tallyMinus-${oil.id}')))
              .onPressed,
          isNull);
      expect(
          tester
              .widget<StepButton>(find.byKey(Key('tallyPlus-${oil.id}')))
              .onPressed,
          isNotNull);
      await tester.tap(find.byKey(Key('tallyMinus-${oil.id}')));
      await tester.pumpAndSettle();
      expect(find.text('0 of 3 × 1 tbsp'), findsOneWidget);
      expect(await db.getTalliesForDate(fixedToday), isEmpty);
    });

    testWidgets('over limit: colour + number, no dialog', (tester) async {
      await pumpToday(tester);
      final nuts = await cat(1);
      final c = TortoColors.light;
      await tester.tap(find.byKey(Key('tallyPlus-${nuts.id}')));
      await tester.pumpAndSettle();
      expect(find.text('1 of 1 × 25 g'), findsOneWidget);
      expect(labelColor(tester, nuts.id), c.textMuted);

      await tester.tap(find.byKey(Key('tallyPlus-${nuts.id}')));
      await tester.pumpAndSettle();
      expect(find.text('2 of 1 × 25 g'), findsOneWidget);
      expect(labelColor(tester, nuts.id), c.link);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      // Second dot is drawn in the over-limit colour.
      final dots = tester
          .widgetList<Container>(find.descendant(
              of: find.byKey(Key('tallyEdit-${nuts.id}')),
              matching: find.byType(Container)))
          .map((w) => (w.decoration as BoxDecoration?)?.color)
          .whereType<Color>()
          .toList();
      expect(dots, [c.tallyInLimit, c.tallyOverLimit]);
    });

    test('labels and dots', () {
      expect(tallyLabel(count: 1, limit: 3, unit: '1 tbsp'), '1 of 3 × 1 tbsp');
      expect(tallyLabel(count: 2, limit: null, unit: '250 ml'),
          '2 × 250 ml · no limit');
      expect(tallyLabel(count: 2, limit: null, unit: ''), '2 · no limit');
      // Limit 0 uses the same form as every other limit (owner playtest).
      expect(tallyLabel(count: 0, limit: 0, unit: '500 ml beer'),
          '0 of 0 × 500 ml beer');
      expect(tallyLabel(count: 1, limit: 0, unit: '500 ml beer'),
          '1 of 0 × 500 ml beer');
      expect(tallyLabel(count: 0, limit: 0, unit: ''), '0 of 0');
      expect(tallyLabel(count: 3, limit: 2, unit: ''), '3 of 2');
      expect(tallyDots(0, 0), isEmpty);
      expect(tallyDots(2, 0), [TallyDot.overLimit, TallyDot.overLimit]);
      expect(isOverLimit(0, 0), isFalse);
      expect(isOverLimit(1, 0), isTrue);
      expect(tallyDots(1, 3),
          [TallyDot.inLimit, TallyDot.empty, TallyDot.empty]);
      expect(tallyDots(2, 1), [TallyDot.inLimit, TallyDot.overLimit]);
      expect(tallyDots(2, null), [TallyDot.inLimit, TallyDot.inLimit]);
      expect(tallyDots(50, 1).length, 50); // drawn as one bar, see below
      expect(tallyDots(4, 3, kind: TallyKind.goal),
          everyElement(TallyDot.inLimit));
      expect(isOverLimit(2, 1), isTrue);
      expect(isOverLimit(1, 1), isFalse);
      expect(isOverLimit(9, null), isFalse);
      expect(isOverLimit(9, 1, kind: TallyKind.goal), isFalse);
      expect(isGoalReached(1, 2, TallyKind.goal), isFalse);
      expect(isGoalReached(2, 2, TallyKind.goal), isTrue);
      expect(isGoalReached(3, 2, TallyKind.goal), isTrue);
      expect(isGoalReached(2, 2, TallyKind.limit), isFalse);
      expect(isGoalReached(2, null, TallyKind.count), isFalse);
    });

    testWidgets('goal: neutral below, green with a check from the goal on',
        (tester) async {
      final id = await db.addCategory(
          name: 'Fruit', unit: '1 piece', dailyLimit: 2, kind: TallyKind.goal);
      await pumpToday(tester);
      final handle = tester.ensureSemantics();
      final c = TortoColors.light;
      final check = find.byKey(Key('tallyCheck-$id'));
      Future<void> expectRow(String text, Color color, bool reached) async {
        expect(find.text(text), findsOneWidget);
        expect(labelColor(tester, id), color, reason: text);
        expect(check, reached ? findsOneWidget : findsNothing, reason: text);
        expect(
            tester
                .getSemantics(find.bySemanticsLabel('Edit Fruit'))
                .value,
            reached ? '$text, goal reached' : text);
        await tester.tap(find.byKey(Key('tallyPlus-$id')));
        await tester.pumpAndSettle();
      }

      await expectRow('0 of 2 × 1 piece', c.textMuted, false);
      await expectRow('1 of 2 × 1 piece', c.textMuted, false);
      await expectRow('2 of 2 × 1 piece', c.towardGoal, true);
      await expectRow('3 of 2 × 1 piece', c.towardGoal, true);
      expect(find.textContaining('at least'), findsNothing);
      handle.dispose();
    });

    testWidgets('a limit that is exactly used gets no check', (tester) async {
      final nuts = await cat(1);
      await pumpToday(tester);
      await tester.tap(find.byKey(Key('tallyPlus-${nuts.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('tallyCheck-${nuts.id}')), findsNothing);
    });

    testWidgets('20 tallies fit at 320 dp and with large text',
        (tester) async {
      await loadAppFonts();
      await db.addCategory(
          name: 'Goal', unit: '250 ml', dailyLimit: 20, kind: TallyKind.goal);
      await db.addCategory(
          name: 'Longest', unit: '500 ml beers', dailyLimit: 20,
          kind: TallyKind.goal);
      await db.addCategory(name: 'Limit', unit: '1 tbsp', dailyLimit: 20);
      await db.addCategory(name: 'Eight', dailyLimit: 8);
      final all = await db.getActiveCategories();
      for (final c in all) {
        for (var i = 0; i < 20; i++) {
          await db.incrementTally(fixedToday, c.id);
        }
      }
      for (final width in [320.0, 390.0]) {
        for (final scale in [1.0, 2.0, 3.0]) {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(MaterialApp(
            theme: buildTheme(Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(
                  size: Size(width, 844),
                  textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(36, 0, 29, 0), // as Today
                  child: Column(children: [
                    for (final c in all)
                      TallyRow(
                          category: c,
                          count: 20,
                          onEdit: () {},
                          onAdd: () {},
                          onRemove: () {}),
                  ]),
                ),
              ),
            ),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$width × $scale');
          if (scale == 1) {
            // Nothing cut off; one line, except for the longest unit
            // together with a check at 320 dp.
            for (final c in all) {
              final label = find.byKey(Key('tallyLabel-${c.id}'));
              final p = tester.renderObject<RenderParagraph>(find.descendant(
                  of: label, matching: find.byType(RichText)));
              expect(p.didExceedMaxLines, isFalse);
              if (width > 320 || c.name != 'Longest') {
                expect(p.size.height, lessThan(20),
                    reason: '$width ${c.name}');
              }
            }
            expect(find.byKey(const Key('tallyBar')), findsWidgets);
          }
        }
      }
    });

    testWidgets('± have semantic labels and 48 px tap targets',
        (tester) async {
      await pumpToday(tester);
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Oil and spreads: add tally'), findsOneWidget);
      expect(find.bySemanticsLabel('Oil and spreads: remove tally'),
          findsOneWidget);
      expect(find.bySemanticsLabel('Raise weight by 0.05 kg'), findsOneWidget);
      expect(find.bySemanticsLabel('Lower weight by 0.05 kg'), findsOneWidget);
      for (final b in tester.widgetList(find.byType(StepButton))) {
        final size = tester.getSize(find.byWidget(b));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
    });
  });

  group('weight today', () {
    testWidgets('field is empty without an entry for today', (tester) async {
      await db.upsertEntry('2026-12-25', 81.5); // yesterday only
      await pumpToday(tester);
      expect(fieldText(tester), '');
    });

    testWidgets('+ / − change today by 0.05 and save', (tester) async {
      expect(weightStepHundredths, 5); // owner decision E19
      await db.upsertEntry(fixedToday, 81.4);
      await pumpToday(tester);
      expect(fieldText(tester), '81.40');

      await tester.tap(find.bySemanticsLabel('Raise weight by 0.05 kg'));
      await tester.pumpAndSettle();
      expect((await db.getEntryForDate(fixedToday))!.weightKg, 81.45);
      expect(fieldText(tester), '81.45');

      await tester.tap(find.bySemanticsLabel('Lower weight by 0.05 kg'));
      await tester.tap(find.bySemanticsLabel('Lower weight by 0.05 kg'));
      await tester.tap(find.bySemanticsLabel('Lower weight by 0.05 kg'));
      await tester.pumpAndSettle();
      expect((await db.getEntryForDate(fixedToday))!.weightKg, 81.3);
    });

    testWidgets('stepping stays exact in hundredths (no float drift)',
        (tester) async {
      await db.upsertEntry(fixedToday, 79.95);
      await pumpToday(tester);
      for (var i = 0; i < 7; i++) {
        await tester.tap(find.bySemanticsLabel('Raise weight by 0.05 kg'));
        await tester.pumpAndSettle();
      }
      // 79.95 + 7 × 0.05 = 80.30 exactly, not 80.29999…
      expect((await db.getEntryForDate(fixedToday))!.weightKg, 80.3);
      expect(fieldText(tester), '80.30');
    });

    testWidgets('− on an empty field starts from the last weight',
        (tester) async {
      await db.upsertEntry('2026-12-25', 81.5);
      await pumpToday(tester);
      await tester.tap(find.bySemanticsLabel('Lower weight by 0.05 kg'));
      await tester.pumpAndSettle();
      expect((await db.getEntryForDate(fixedToday))!.weightKg, 81.45);
      expect((await db.getEntryForDate('2026-12-25'))!.weightKg, 81.5);
    });

    testWidgets('typed value with comma is saved; lbs and comma shown',
        (tester) async {
      await pumpToday(tester);
      await tester.enterText(
          find.byKey(const Key('weightTodayField')), '80,25');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect((await db.getEntryForDate(fixedToday))!.weightKg, 80.25);

      decimalSeparatorNotifier.value = DecimalSeparator.comma;
      useLbsNotifier.value = true;
      await tester.pumpAndSettle();
      // 80.25 kg × 2.20462 = 176.92 lbs
      expect(fieldText(tester), '176,92');
      expect(find.bySemanticsLabel('Raise weight by 0,05 lbs'), findsOneWidget);
    });

    testWidgets('typing the stored value with one decimal saves nothing',
        (tester) async {
      var saves = 0;
      phoneView(tester);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: WeightTodayCard(
            todayKg: 81.4,
            fallbackKg: null,
            useLbs: false,
            separator: DecimalSeparator.dot,
            onSave: (_) async => saves++,
          ),
        ),
      ));
      await tester.enterText(
          find.byKey(const Key('weightTodayField')), '81.4');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(saves, 0);
      expect(fieldText(tester), '81.40');
    });

    testWidgets('comma setting alone re-formats the field', (tester) async {
      await db.upsertEntry(fixedToday, 81.4);
      await pumpToday(tester);
      expect(fieldText(tester), '81.40');
      decimalSeparatorNotifier.value = DecimalSeparator.comma;
      await tester.pumpAndSettle();
      expect(fieldText(tester), '81,40');
    });

    testWidgets('a failing save shows a message', (tester) async {
      phoneView(tester);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: WeightTodayCard(
            todayKg: 81.4,
            fallbackKg: null,
            useLbs: false,
            separator: DecimalSeparator.dot,
            onSave: (_) async => throw Exception('disk full'),
          ),
        ),
      ));
      await tester.tap(find.bySemanticsLabel('Raise weight by 0.05 kg'));
      await tester.pumpAndSettle();
      expect(find.text('Could not save the weight. Please try again.'),
          findsOneWidget);
      expect(fieldText(tester), '81.40'); // stored value shown again
    });

    testWidgets('out-of-range input is not saved', (tester) async {
      await pumpToday(tester);
      await tester.enterText(find.byKey(const Key('weightTodayField')), '5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(await db.getEntryForDate(fixedToday), isNull);
      expect(find.textContaining('between 20.00 and 500.00 kg'), findsOneWidget);
    });

    test('fieldText always shows two decimals; parse takes one or two', () {
      expect(WeightTodayCard.fieldText(81.4, false), '81.40');
      expect(WeightTodayCard.fieldText(79.95, false), '79.95');
      expect(WeightTodayCard.fieldText(80, false), '80.00');
      expect(WeightTodayCard.parse('81.4'), 81.4);
      expect(WeightTodayCard.parse('81,45'), 81.45);
      expect(WeightTodayCard.parse(' 80,5 '), 80.5);
      expect(WeightTodayCard.parse('abc'), isNull);
    });
  });

  group('trend panel', () {
    test('trend, 7-day change and 8-day line from the EMA', () {
      final entries = [
        for (var d = 1; d <= 10; d++)
          WeightEntry(
              date: '2026-12-${(16 + d).toString().padLeft(2, '0')}',
              weightKg: 90.0 - d * 0.1),
      ];
      final t = computeTodayTrend(entries, fixedToday);
      final trend = calculateTrend(
          {for (final e in entries) e.date: e.weightKg});
      expect(t.current, trend['2026-12-26']);
      expect(t.weekAgo, trend['2026-12-19']);
      expect(t.line.length, 8);
      expect(t.line.first, trend['2026-12-19']);
      expect(t.line.last, trend['2026-12-26']);
      expect(t.todayKg, closeTo(89.0, 1e-9));
      expect(t.fallbackKg, closeTo(89.1, 1e-9));
    });

    test('no entries and future entries', () {
      final empty = computeTodayTrend(const [], fixedToday);
      expect(empty.current, isNull);
      expect(empty.line, everyElement(isNull));
      final future = computeTodayTrend(
          const [WeightEntry(date: '2026-12-30', weightKg: 80)], fixedToday);
      expect(future.current, isNull);
    });

    testWidgets('change has a sign and always the mockup colour (E15)',
        (tester) async {
      for (var d = 0; d < 8; d++) {
        await db.upsertEntry(
            dateToString(DateTime(2026, 12, 19 + d)), 82.0 - d * 0.2);
      }
      await pumpToday(tester);
      TurtleShell shell() => tester.widget(find.byType(TurtleShell));
      Color changeColor() => tester
          .widget<Text>(find.text(shell().changeText))
          .style!
          .color!;
      expect(shell().changeText, startsWith('−'));
      expect(shell().changeText, endsWith('kg in 7 days'));
      expect(changeColor(), const Color(0xFFF0D497));

      goalNotifier.value = WeightGoal.gain;
      await tester.pumpAndSettle();
      expect(changeColor(), const Color(0xFFF0D497));
    });
  });

  group('categories', () {
    testWidgets('name is required', (tester) async {
      await pumpToday(tester);
      await tester.tap(find.byKey(const Key('addCategory')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categorySave')));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a name.'), findsOneWidget);
      expect((await db.getActiveCategories()).length, 3);
    });

    testWidgets('name capped at 24, unit at 12; limit 0–20', (tester) async {
      await pumpToday(tester);
      await tester.tap(find.byKey(const Key('addCategory')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('categoryName')), 'A' * 30);
      await tester.enterText(
          find.byKey(const Key('categoryUnit')), 'u' * 20);
      for (var i = 0; i < 25; i++) {
        await tester.tap(find.bySemanticsLabel('Raise daily limit'));
      }
      await tester.pumpAndSettle();
      expect(find.text('At most 20 a day'), findsOneWidget);
      await tester.tap(find.byKey(const Key('categorySave')));
      await tester.pumpAndSettle();
      final added = (await db.getActiveCategories()).last;
      expect(added.name, 'A' * 24);
      expect(added.unit, 'u' * 12);
      expect(added.dailyLimit, 20);
    });

    testWidgets('suggestion fills name, size and limit', (tester) async {
      await pumpToday(tester);
      await tester.tap(find.byKey(const Key('addCategory')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alcohol'));
      await tester.pumpAndSettle();
      expect(find.text('At most 0 a day'), findsOneWidget);
      await tester.tap(find.text('200 ml wine'));
      await tester.tap(find.byKey(const Key('categorySave')));
      await tester.pumpAndSettle();
      final a = (await db.getActiveCategories()).last;
      expect((a.name, a.unit, a.dailyLimit, a.presetKey),
          ('Alcohol', '200 ml wine', 0, 'alcohol'));
      expect(find.text('0 of 0 × 200 ml wine'), findsOneWidget);
    });

    testWidgets('cappuccino: one unit, limit 1, kcal info, no WHO line',
        (tester) async {
      // A suggestion only: a fresh install does not have it.
      expect((await db.getActiveCategories()).map((c) => c.presetKey),
          ['oil', 'nuts', 'snacks']);
      await pumpToday(tester);
      await tester.tap(find.byKey(const Key('addCategory')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cappuccino'));
      await tester.pumpAndSettle();
      expect(find.text('At most 1 a day'), findsOneWidget);
      expect(
          find.text('150 ml ≈ 80 kcal with barista oat milk or whole milk, '
              'no sugar.'),
          findsOneWidget);
      expect(find.textContaining('WHO'), findsNothing);
      // Only in the unit field: no size chips for a single size.
      expect(find.text('150 ml'), findsOneWidget);
      await tester.tap(find.byKey(const Key('categorySave')));
      await tester.pumpAndSettle();
      final a = (await db.getActiveCategories()).last;
      expect((a.name, a.unit, a.dailyLimit, a.presetKey),
          ('Cappuccino', '150 ml', 1, 'cappuccino'));
      expect(find.text('0 of 1 × 150 ml'), findsOneWidget);
    });

    testWidgets('suggestion chips fit 320 dp at normal and large text',
        (tester) async {
      await loadAppFonts(); // real glyph widths, not the square test font
      for (final scale in [1.0, 2.0]) {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: buildTheme(Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(
                size: const Size(320, 640),
                textScaler: TextScaler.linear(scale)),
            child: Scaffold(body: CategorySheet(database: db)),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'scale $scale');
        for (final name in ['Sugary drinks', 'Alcohol', 'Cappuccino']) {
          final r = tester.getRect(find.text(name));
          expect(r.left, greaterThanOrEqualTo(20), reason: '$name $scale');
          expect(r.right, lessThanOrEqualTo(300), reason: '$name $scale');
          // One line: a wrapped label would be cut off in the 44 px chip.
          expect(r.height, lessThan(44), reason: '$name $scale');
        }
      }
    });

    testWidgets('Limit, Goal, Just count: at least 48 dp to tap',
        (tester) async {
      await loadAppFonts();
      for (final width in [320.0, 390.0]) {
        for (final scale in [1.0, 2.0]) {
          tester.view.physicalSize = Size(width, 1600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(MaterialApp(
            theme: buildTheme(Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(
                  size: Size(width, 1600),
                  textScaler: TextScaler.linear(scale)),
              child: Scaffold(body: CategorySheet(database: db)),
            ),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (final t in ['Limit (at most)', 'Goal (at least)', 'Just count']) {
            final size = tester.getSize(find
                .ancestor(of: find.text(t), matching: find.byType(InkWell))
                .first);
            expect(size.height, greaterThanOrEqualTo(48),
                reason: '$t, $width dp, × $scale');
            expect(size.width, greaterThanOrEqualTo(48));
          }
        }
      }
    });

    testWidgets('from 5 active on: a recommendation that blocks nothing',
        (tester) async {
      final hint = find.byKey(const Key('categoryRecommendation'));
      await db.addCategory(name: 'Bread', dailyLimit: 2);
      await pumpToday(tester);
      expect(hint, findsNothing);
      await db.addCategory(name: 'Cheese', dailyLimit: null);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(hint).data,
          'We recommend up to 5, so it stays simple.');

      await tester.ensureVisible(find.byKey(const Key('addCategory')));
      await tester.tap(find.byKey(const Key('addCategory')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('categoryName')), 'Wine');
      await tester.ensureVisible(find.byKey(const Key('categorySave')));
      await tester.tap(find.byKey(const Key('categorySave')));
      await tester.pumpAndSettle();
      expect(await db.getActiveCategories(), hasLength(6));
    });

    testWidgets('12 categories: Today scrolls to the last one and the button',
        (tester) async {
      for (var i = 0; i < 9; i++) {
        await db.addCategory(name: 'Number $i', dailyLimit: i);
      }
      await pumpToday(tester);
      expect(tester.takeException(), isNull);
      final last = (await db.getActiveCategories()).last;
      final plus = find.byKey(Key('tallyPlus-${last.id}'));
      await tester.drag(
          find.byType(SingleChildScrollView).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      await tester.tap(plus);
      await tester.pumpAndSettle();
      expect((await db.getTalliesForDate(fixedToday)).single.categoryId,
          last.id);
      expect(find.byKey(const Key('addCategory')).hitTestable(),
          findsOneWidget);
    });

    testWidgets('three kinds: goal is at least 1, just count has no number',
        (tester) async {
      await pumpToday(tester);
      await tester.tap(find.byKey(const Key('addCategory')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alcohol')); // limit 0
      await tester.pumpAndSettle();
      await tester.tap(find.text('Goal (at least)'));
      await tester.pumpAndSettle();
      expect(find.text('At least 1 a day'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Lower daily goal'));
      await tester.pumpAndSettle();
      expect(find.text('At least 1 a day'), findsOneWidget);
      // Back to the limit: the preset's 0 is still there.
      await tester.tap(find.text('Limit (at most)'));
      await tester.pumpAndSettle();
      expect(find.text('At most 0 a day'), findsOneWidget);
      await tester.tap(find.text('Just count'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('categoryLimitText')), findsNothing);
      await tester.tap(find.text('Goal (at least)'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Raise daily goal'));
      await tester.tap(find.byKey(const Key('categorySave')));
      await tester.pumpAndSettle();
      final a = (await db.getActiveCategories()).last;
      expect((a.dailyLimit, a.kind), (2, TallyKind.goal));

      // Editing shows the goal again and can make it a plain count.
      await tester.ensureVisible(find.byKey(Key('tallyEdit-${a.id}')));
      await tester.tap(find.byKey(Key('tallyEdit-${a.id}')));
      await tester.pumpAndSettle();
      expect(find.text('At least 2 a day'), findsOneWidget);
      await tester.tap(find.text('Just count'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categorySave')));
      await tester.pumpAndSettle();
      final b = (await db.getActiveCategories()).last;
      expect((b.dailyLimit, b.kind), (null, TallyKind.count));
    });

    testWidgets('add sheet shows only the WHO line (E16)', (tester) async {
      await pumpToday(tester);
      await tester.tap(find.byKey(const Key('addCategory')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sugary drinks'));
      await tester.pumpAndSettle();
      expect(find.text('WHO: keep free sugars below 10% of your energy.'),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(BottomSheet),
              matching: find.textContaining('kcal')),
          findsNothing);
    });

    testWidgets('selected labels: w600 light, w700 dark (optical)',
        (tester) async {
      for (final (b, w) in [
        (Brightness.light, FontWeight.w600),
        (Brightness.dark, FontWeight.w700),
      ]) {
        phoneView(tester);
        await tester.pumpWidget(todayApp(db, brightness: b));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('addCategory')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sugary drinks'));
        await tester.pumpAndSettle();
        FontWeight? weight(String text) => tester
            .widgetList<RichText>(find.descendant(
                of: find.byType(BottomSheet), matching: find.byType(RichText)))
            .firstWhere((r) => r.text.toPlainText() == text)
            .text
            .style
            ?.fontWeight;
        expect(weight('Sugary drinks'), w); // selected chip
        expect(weight('350 ml'), w); // selected size
        expect(weight('Alcohol'), FontWeight.w600); // unselected chip
        expect(weight('Just count'), FontWeight.w600);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('edit: rename + just count; archive keeps tallies',
        (tester) async {
      await pumpToday(tester);
      final snacks = await cat(2);
      await tester.tap(find.byKey(Key('tallyPlus-${snacks.id}')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(Key('tallyEdit-${snacks.id}')));
      await tester.pumpAndSettle();
      expect(find.text('Edit category'), findsOneWidget);
      // Snacks info: the pack rule as one short line.
      expect(find.textContaining('Pack says kcal? Divide by 150.'),
          findsOneWidget);
      await tester.enterText(find.byKey(const Key('categoryName')), 'Treats');
      await tester.tap(find.text('Just count'));
      await tester.tap(find.byKey(const Key('categorySave')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Treats'), findsOneWidget);
      expect(find.text('1 × 150 kcal · no limit'), findsOneWidget);

      await tester.tap(find.byKey(Key('tallyEdit-${snacks.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categoryArchive')));
      await tester.pumpAndSettle();
      expect(find.text('Archive Treats?'), findsOneWidget);
      expect(find.text('Past tallies stay.'), findsOneWidget);
      // Cancel keeps the category.
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect((await db.getActiveCategories()).length, 3);
      await tester.tap(find.byKey(const Key('categoryArchive')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categoryArchiveConfirm')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Treats'), findsNothing);
      expect((await db.getTalliesForDate(fixedToday)).single.count, 1);
    });

    testWidgets('custom category stores optional info', (tester) async {
      await pumpToday(tester);
      await tester.tap(find.byKey(const Key('addCategory')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('categoryName')), 'Bread');
      await tester.enterText(
          find.byKey(const Key('categoryNote')), '1 slice ≈ 100 kcal');
      await tester.tap(find.byKey(const Key('categorySave')));
      await tester.pumpAndSettle();
      final b = (await db.getActiveCategories()).last;
      expect((b.name, b.note, b.presetKey), ('Bread', '1 slice ≈ 100 kcal', null));
    });
  });

  testWidgets('Suggested limits link calls the hook', (tester) async {
    var opened = 0;
    await pumpToday(tester, onOpenSuggestedLimits: (_) {
      opened++;
    });
    await tester.tap(find.byKey(const Key('suggestedLimitsLink')));
    await tester.pumpAndSettle();
    expect(opened, 1);
  });

  testWidgets('openSuggestedLimits shows the real page with "Back to today"',
      (tester) async {
    phoneView(tester);
    final deps = LimitsDeps(
      loadTrendKg: () async => 75,
      loadInputs: () async => const EnergyInputs(),
      saveInputs: (_) async {},
    );
    await tester.pumpWidget(todayApp(db,
        onOpenSuggestedLimits: (ctx) => openSuggestedLimits(ctx, deps: deps),
        checkNewLimits: () async => false));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('suggestedLimitsLink')));
    await tester.pumpAndSettle();
    expect(find.byType(LimitsScreen), findsOneWidget);
    await tester.tap(find.text('Back to today'));
    await tester.pumpAndSettle();
    expect(find.byType(LimitsScreen), findsNothing);
    expect(find.byKey(const Key('suggestedLimitsLink')), findsOneWidget);
  });

  group('new-limits hint (5 kg)', () {
    final hint = find.byKey(const Key('todayNewLimitsHint'));

    testWidgets('hidden when the check says no', (tester) async {
      await pumpToday(tester, checkNewLimits: () async => false);
      expect(hint, findsNothing);
    });

    testWidgets('shown when offered; tap opens limits, nothing changes',
        (tester) async {
      await seedMockup(db);
      final before = await db.getActiveCategories();
      var opened = 0;
      await pumpToday(tester,
          checkNewLimits: () async => true,
          onOpenSuggestedLimits: (_) {
            opened++;
          });
      expect(hint, findsOneWidget);
      expect(find.text(newLimitsHintText), findsOneWidget);
      await tester.tap(hint);
      await tester.pumpAndSettle();
      expect(opened, 1);
      final after = await db.getActiveCategories();
      expect([for (final c in after) c.dailyLimit],
          [for (final c in before) c.dailyLimit]);
    });

    testWidgets('real check: basis 5 kg or more from the trend → hint',
        (tester) async {
      await seedMockup(db);
      // Trend of the mockup weights is about 82 kg; basis 76 kg = 6 kg off.
      SharedPreferences.setMockInitialValues(
          {EnergyPrefs.keyLimitsBasisKg: 76.0});
      await pumpToday(tester);
      expect(hint, findsOneWidget);
    });

    testWidgets('real check: basis within 5 kg → no hint', (tester) async {
      await seedMockup(db);
      SharedPreferences.setMockInitialValues(
          {EnergyPrefs.keyLimitsBasisKg: 80.0});
      await pumpToday(tester);
      expect(hint, findsNothing);
    });

    testWidgets('real check: no limits applied yet → no hint',
        (tester) async {
      await seedMockup(db);
      await pumpToday(tester);
      expect(hint, findsNothing);
    });

    testWidgets('re-checks after the limits page closes', (tester) async {
      var offer = true;
      await pumpToday(tester,
          checkNewLimits: () async => offer,
          onOpenSuggestedLimits: (_) async {
            // Stands for "Use these limits": the new basis ends the offer.
            offer = false;
          });
      expect(hint, findsOneWidget);
      await tester.tap(hint);
      await tester.pumpAndSettle();
      expect(hint, findsNothing);
    });

    testWidgets('re-checks when a weight is saved', (tester) async {
      var offer = false;
      await pumpToday(tester, checkNewLimits: () async => offer);
      expect(hint, findsNothing);
      offer = true;
      await db.upsertEntry(fixedToday, 90);
      await tester.pumpAndSettle();
      expect(hint, findsOneWidget);
    });
  });
}

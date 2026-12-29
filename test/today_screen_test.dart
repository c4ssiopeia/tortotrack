import 'package:flutter/foundation.dart' show TextTreeRenderer;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_test/flutter_test.dart' as flutter_test;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/limits_screen.dart';
import 'package:tortotrack/src/energy_prefs.dart';
import 'package:tortotrack/pages/today_screen.dart';
import 'package:tortotrack/src/theme.dart';
import 'package:tortotrack/widgets/category_sheet.dart';
import 'package:tortotrack/widgets/day_sheet.dart';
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
      await loadAppFonts(); // the box font leaves room for a bar only
      await pumpToday(tester);
      final nuts = await cat(1);
      final c = TortoColors.light;
      await tester.tap(find.byKey(Key('tallyPlus-${nuts.id}')));
      await tester.pumpAndSettle();
      expect(find.text('1 of 1 × 25 g'), findsOneWidget);
      expect(labelColor(tester, nuts.id), c.towardGoal);

      await tester.tap(find.byKey(Key('tallyPlus-${nuts.id}')));
      await tester.pumpAndSettle();
      expect(find.text('2 of 1 × 25 g'), findsOneWidget);
      expect(labelColor(tester, nuts.id), c.link);
      expect(find.byKey(Key('tallyCheck-${nuts.id}')), findsNothing);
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
          [TallyDot.used, TallyDot.free, TallyDot.free]);
      expect(tallyDots(3, 3), everyElement(TallyDot.used));
      expect(tallyDots(2, 1), [TallyDot.used, TallyDot.overLimit]);
      expect(tallyDots(2, null, kind: TallyKind.count),
          [TallyDot.used, TallyDot.used]);
      expect(tallyDots(1, 2, kind: TallyKind.goal),
          [TallyDot.used, TallyDot.missing]);
      expect(tallyDots(0, 2, kind: TallyKind.goal, dayLogged: false),
          [TallyDot.free, TallyDot.free]);
      expect(tallyDots(50, 1).length, 50); // drawn as one bar, see below
      expect(tallyDots(4, 3, kind: TallyKind.goal),
          everyElement(TallyDot.used));
      expect(isWithinLimit(0, 0, TallyKind.limit), isTrue);
      expect(isWithinLimit(0, 3, TallyKind.limit), isTrue);
      expect(isWithinLimit(3, 3, TallyKind.limit), isTrue);
      expect(isWithinLimit(4, 3, TallyKind.limit), isFalse);
      expect(isWithinLimit(1, 3, TallyKind.goal), isFalse);
      expect(isWithinLimit(1, null, TallyKind.count), isFalse);
      expect(isOverLimit(2, 1), isTrue);
      expect(isOverLimit(1, 1), isFalse);
      expect(isOverLimit(9, null), isFalse);
      expect(isOverLimit(9, 1, kind: TallyKind.goal), isFalse);
      expect(isGoalReached(1, 2, TallyKind.goal), isFalse);
      expect(isGoalReached(2, 2, TallyKind.goal), isTrue);
      expect(isGoalReached(3, 2, TallyKind.goal), isTrue);
      expect(isGoalReached(2, 2, TallyKind.limit), isFalse);
      expect(isBelowGoal(0, 2, TallyKind.goal), isTrue);
      expect(isBelowGoal(1, 2, TallyKind.goal), isTrue);
      expect(isBelowGoal(2, 2, TallyKind.goal), isFalse);
      expect(isBelowGoal(0, 2, TallyKind.limit), isFalse);
      expect(isBelowGoal(0, null, TallyKind.count), isFalse);
      expect(isGoalReached(2, null, TallyKind.count), isFalse);
    });

    testWidgets('goal: red below on a logged day, green with a check from the goal on',
        (tester) async {
      final id = await db.addCategory(
          name: 'Fruit', unit: '1 piece', dailyLimit: 2, kind: TallyKind.goal);
      await pumpToday(tester);
      final handle = tester.ensureSemantics();
      final c = TortoColors.light;
      final check = find.byKey(Key('tallyCheck-$id'));
      Future<void> expectRow(String text, Color color, bool reached,
          {String? spoken}) async {
        expect(find.text(text), findsOneWidget);
        expect(labelColor(tester, id), color, reason: text);
        expect(check, reached ? findsOneWidget : findsNothing, reason: text);
        expect(
            tester
                .getSemantics(find.bySemanticsLabel('Edit Fruit'))
                .value,
            spoken == null ? text : '$text, $spoken');
        await tester.tap(find.byKey(Key('tallyPlus-$id')));
        await tester.pumpAndSettle();
      }

      await expectRow('0 of 2 × 1 piece', c.towardGoal, false); // not logged
      await expectRow('1 of 2 × 1 piece', c.link, false, spoken: 'below goal');
      await expectRow('2 of 2 × 1 piece', c.towardGoal, true,
          spoken: 'goal reached');
      await expectRow('3 of 2 × 1 piece', c.towardGoal, true,
          spoken: 'goal reached');
      expect(find.textContaining('at least'), findsNothing);
      handle.dispose();
    });

    testWidgets('limit: green up to the number, check only when exactly full',
        (tester) async {
      final handle = tester.ensureSemantics();
      Future<(Color, bool, String)> look(int count, int limit,
          {bool dayLogged = true}) async {
        await tester.pumpWidget(MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: TallyRow(
              category: TallyCategory(
                  id: 1, name: 'Oil', unit: '1 tbsp', dailyLimit: limit,
                  sortOrder: 0, archived: false),
              count: count,
              dayLogged: dayLogged,
              onEdit: () {},
              onAdd: () {},
              onRemove: () {},
            ),
          ),
        ));
        await tester.pumpAndSettle();
        return (
          labelColor(tester, 1),
          find.byKey(const Key('tallyCheck-1')).evaluate().isNotEmpty,
          tester.getSemantics(find.bySemanticsLabel('Edit Oil')).value,
        );
      }

      final c = TortoColors.light;
      for (final (count, limit, check) in [
        (0, 3, false),
        (2, 3, false),
        (3, 3, true),
        (0, 1, false),
        (1, 1, true),
        (0, 0, true),
      ]) {
        expect(await look(count, limit), (
          c.towardGoal,
          check,
          '$count of $limit × 1 tbsp, within limit',
        ));
      }
      expect(await look(4, 3), (c.link, false, '4 of 3 × 1 tbsp, over limit'));
      for (final limit in [3, 0]) {
        expect(await look(0, limit, dayLogged: false),
            (c.towardGoal, false, '0 of $limit × 1 tbsp'));
      }
      handle.dispose();
    });

    testWidgets('dots: used filled, room left outlined green, missing red',
        (tester) async {
      await loadAppFonts(); // the box font leaves room for a bar only
      final c = TortoColors.light;
      final oil = await cat(0);
      final fruit = await db.addCategory(
          name: 'Fruit', dailyLimit: 3, kind: TallyKind.goal);
      await pumpToday(tester);
      Future<void> expectDots(int id, List<Color?> fill, List<Color?> border) async {
        final dots = tester
            .widgetList<Container>(find.descendant(
                of: find.byKey(Key('tallyEdit-$id')),
                matching: find.byType(Container)))
            .map((w) => w.decoration! as BoxDecoration)
            .toList();
        expect(dots.map((d) => d.color), fill);
        expect(dots.map((d) => d.border?.top.color), border);
      }

      final green = c.tallyInLimit;
      // Nothing logged yet: nothing is missing either.
      await expectDots(fruit, [null, null, null], [green, green, green]);
      for (final id in [oil.id, oil.id, fruit, fruit]) {
        await db.incrementTally(fixedToday, id);
      }
      await tester.pumpAndSettle();
      await expectDots(oil.id, [green, green, null], [null, null, green]);
      await expectDots(
          fruit, [green, green, null], [null, null, c.tallyOverLimit]);
    });

    testWidgets('just count: neutral label, no check', (tester) async {
      final id = await db.addCategory(name: 'Coffee', dailyLimit: null);
      await db.incrementTally(fixedToday, id);
      await pumpToday(tester);
      expect(labelColor(tester, id), TortoColors.light.textMuted);
      expect(find.byKey(Key('tallyCheck-$id')), findsNothing);
    });

    /// Parts of the bar in the row of category [id] as (width, colour), and
    /// the colour of its outline; `null` if the row has no bar.
    (List<(double, Color)>, Color?)? barOf(WidgetTester tester, int id) {
      final bar = find.descendant(
          of: find.byKey(Key('tallyEdit-$id')),
          matching: find.byKey(const Key('tallyBar')));
      if (bar.evaluate().isEmpty) return null;
      Finder inBar(Type t) =>
          find.descendant(of: bar, matching: find.byType(t));
      final box = tester.widget<DecoratedBox>(inBar(DecoratedBox).first);
      return (
        [
          for (final e in inBar(ColoredBox).evaluate())
            (e.size!.width, (e.widget as ColoredBox).color),
        ],
        (box.decoration as BoxDecoration).border?.top.color,
      );
    }

    testWidgets('bar: same colours in proportion, outline only for free slots',
        (tester) async {
      final c = TortoColors.light;
      final green = c.tallyInLimit;
      final red = c.tallyOverLimit;
      const none = Colors.transparent;
      Future<void> expectBar(int count, int number, TallyKind kind,
          List<(double, Color)> parts, Color? outline) async {
        await tester.pumpWidget(MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: TallyRow(
              category: TallyCategory(
                  id: 1, name: 'Water', unit: '', dailyLimit: number,
                  kind: kind, sortOrder: 0, archived: false),
              count: count,
              dayLogged: true,
              onEdit: () {},
              onAdd: () {},
              onRemove: () {},
            ),
          ),
        ));
        await tester.pumpAndSettle();
        final (gotParts, gotOutline) = barOf(tester, 1)!;
        final reason = '$count of $number $kind';
        expect(gotParts.map((p) => p.$2), parts.map((p) => p.$2),
            reason: reason);
        for (final (i, p) in parts.indexed) {
          expect(gotParts[i].$1, moreOrLessEquals(p.$1), reason: reason);
        }
        expect(gotOutline, outline, reason: reason);
      }

      // The bar is 72 px wide.
      await expectBar(5, 12, TallyKind.limit, [(30, green), (42, none)], green);
      await expectBar(5, 12, TallyKind.goal, [(30, green), (42, none)], red);
      for (final kind in [TallyKind.limit, TallyKind.goal]) {
        await expectBar(12, 12, kind, [(72, green)], null);
      }
      await expectBar(15, 3, TallyKind.limit,
          [(72 * 3 / 15, green), (72 * 12 / 15, red)], null);
      await expectBar(15, 3, TallyKind.goal, [(72, green)], null);
      await expectBar(15, 0, TallyKind.limit, [(72, red)], null);
      // A small part keeps a visible width.
      await expectBar(21, 20, TallyKind.limit, [(64, green), (8, red)], null);
      await expectBar(42, 3, TallyKind.limit, [(8, green), (64, red)], null);
      await expectBar(19, 20, TallyKind.goal, [(64, green), (8, none)], red);
    });

    Widget screenApp(String screen) => screen == 'Today'
        ? todayApp(db)
        : MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
                body:
                    DaySheet(database: db, day: fixedNow, today: fixedNow)));

    for (final (screen, width, scale) in [
      for (final screen in ['Today', 'day sheet'])
        for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (390.0, 1.0)])
          (screen, width, scale),
    ]) {
      testWidgets('up to 42 tallies at $width dp: $screen, text × $scale',
          (tester) async {
        await loadAppFonts();
        final rows = <(int, int, int?, TallyKind)>[];
        for (final (count, number, kind) in [
          (42, 3, TallyKind.limit),
          (20, 20, TallyKind.limit),
          (21, 20, TallyKind.limit),
          (42, 20, TallyKind.limit),
          (5, 20, TallyKind.goal),
          (20, 20, TallyKind.goal),
          (42, 20, TallyKind.goal),
          (42, null, TallyKind.count),
        ]) {
          final id = await db.addCategory(
              name: 'Row ${rows.length}', unit: '250 ml',
              dailyLimit: number, kind: kind);
          for (var i = 0; i < count; i++) {
            await db.incrementTally(fixedToday, id);
          }
          rows.add((id, count, number, kind));
        }
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final errors = <String>[];
        final report = FlutterError.onError;
        FlutterError.onError = (d) =>
            errors.add(TextTreeRenderer().render(d.toDiagnosticsNode()));
        await tester.pumpWidget(screenApp(screen));
        await tester.pumpAndSettle();
        FlutterError.onError = report;
        expect(errors, isEmpty);

        final c = TortoColors.light;
        for (final (id, count, number, kind) in rows) {
          final reason = '$count of $number $kind';
          final label = find.byKey(Key('tallyLabel-$id'));
          expect(tester.widget<Text>(label).data,
              number == null ? '42 × 250 ml · no limit' : '$count of $number × 250 ml');
          expect(
              tester
                  .renderObject<RenderParagraph>(find.descendant(
                      of: label, matching: find.byType(RichText)))
                  .didExceedMaxLines,
              isFalse,
              reason: reason);
          final over = isOverLimit(count, number, kind: kind);
          final below = isBelowGoal(count, number, kind);
          expect(
              labelColor(tester, id),
              over || below
                  ? c.link
                  : (number == null ? c.textMuted : c.towardGoal),
              reason: reason);
          expect(
              find.byKey(Key('tallyCheck-$id')),
              count == 20 || (kind == TallyKind.goal && count > 20)
                  ? findsOneWidget
                  : findsNothing,
              reason: reason);
          final bar = barOf(tester, id);
          if (width == 390) expect(bar, isNotNull, reason: reason);
          if (bar == null) continue; // no room beside the label
          final (parts, outline) = bar;
          expect(parts.any((p) => p.$2 == c.tallyOverLimit && p.$1 >= 8), over,
              reason: reason);
          expect(outline, below ? c.tallyOverLimit : null, reason: reason);
        }
      });
    }

    for (final screen in ['Today', 'day sheet']) {
      testWidgets('+ is disabled from 42 tallies on: $screen', (tester) async {
        final handle = tester.ensureSemantics();
        phoneView(tester);
        final oil = await cat(0);
        final nuts = await cat(1);
        for (var i = 0; i < 41; i++) {
          await db.incrementTally(fixedToday, oil.id);
        }
        // Data of an older version, which allowed 99.
        final raw = await databaseFactoryFfiNoIsolate
            .openDatabase(inMemoryDatabasePath); // same instance as [db]
        await raw.insert('tally_entries', {
          'date': fixedToday, 'category_id': nuts.id, 'count': 50,
          'limit_at_day': 1,
        });
        await tester.pumpWidget(screenApp(screen));
        await tester.pumpAndSettle();

        Finder plus(TallyCategory c) => find.byKey(Key('tallyPlus-${c.id}'));
        void expectPlus(TallyCategory c, String text, bool enabled) {
          expect(find.textContaining(text), findsOneWidget);
          expect(tester.widget<StepButton>(plus(c)).onPressed != null, enabled);
          expect(
              tester.getSemantics(
                  find.bySemanticsLabel('${c.name}: add tally')),
              isSemantics(
                  isButton: true, hasEnabledState: true, isEnabled: enabled));
        }

        expectPlus(oil, '41 of 3', true);
        expectPlus(nuts, '50 of 1', false);
        final active = tester.widget<StepButton>(plus(oil));
        final off = tester.widget<StepButton>(plus(nuts));
        expect(off.background, isNot(active.background));
        expect(off.foreground, isNot(active.foreground));

        await tester.tap(plus(oil));
        await tester.pumpAndSettle();
        expectPlus(oil, '42 of 3', false);
        await tester.tap(plus(oil));
        await tester.tap(plus(nuts));
        await tester.pumpAndSettle();
        expectPlus(oil, '42 of 3', false);
        expectPlus(nuts, '50 of 1', false);
        expect(find.byType(SnackBar), findsNothing);

        await tester.tap(find.byKey(Key('tallyMinus-${oil.id}')));
        await tester.tap(find.byKey(Key('tallyMinus-${nuts.id}')));
        await tester.pumpAndSettle();
        expectPlus(oil, '41 of 3', true);
        expectPlus(nuts, '49 of 1', false);
        handle.dispose();
      });
    }

    testWidgets('the check never turns dots into a bar', (tester) async {
      await loadAppFonts();
      phoneView(tester); // 390 dp
      for (final kind in [TallyKind.limit, TallyKind.goal]) {
        for (var number = 5; number <= 9; number++) {
          final barAt = <int, bool>{};
          for (var count = 0; count <= number; count++) {
            await tester.pumpWidget(MaterialApp(
              theme: buildTheme(Brightness.light),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.fromLTRB(36, 0, 29, 0), // as Today
                  child: TallyRow(
                    category: TallyCategory(
                        id: 1, name: 'Oil', unit: '1 tbsp', dailyLimit: number,
                        kind: kind, sortOrder: 0, archived: false),
                    count: count,
                    dayLogged: true,
                    onEdit: () {},
                    onAdd: () {},
                    onRemove: () {},
                  ),
                ),
              ),
            ));
            barAt[count] = barOf(tester, 1) != null;
          }
          expect(find.byKey(const Key('tallyCheck-1')), findsOneWidget);
          expect(barAt.values.toSet(), hasLength(1),
              reason: '${kind.name} $number: $barAt');
        }
      }
    });

    for (final (width, scale) in [
      for (final width in [320.0, 390.0])
        for (final scale in [1.0, 2.0]) (width, scale),
    ]) {
      testWidgets('row height never jumps, unit never cut: $width × $scale',
          (tester) async {
        await loadAppFonts();
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        for (final (name, unit, number, kind) in [
          ('Nuts', '25 g', 1, TallyKind.limit),
          ('Nuts', '25 g', 1, TallyKind.goal),
          ('Oil', '1 tbsp', 3, TallyKind.limit),
          ('Fruit', '1 piece', 3, TallyKind.goal),
          ('Alcohol', '500 ml beer', 0, TallyKind.limit),
          ('Longest', '500 ml beers', 2, TallyKind.limit),
          // Just fits with a "1", not with a "0" (320 × 1.0, 390 × 2.0).
          ('Ten', '500 ml beers', 10, TallyKind.goal),
          ('Ten', '250 ml', 10, TallyKind.goal),
        ]) {
          final heights = <double>[];
          final wrapWidths = <double>{};
          for (final count in [0, 1, 2, 3, 9, 10, 11]) {
            await tester.pumpWidget(MaterialApp(
              theme: buildTheme(Brightness.light),
              home: MediaQuery(
                data: MediaQueryData(
                    size: Size(width, 844),
                    textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: SingleChildScrollView( // free height, as Today
                    padding: const EdgeInsets.fromLTRB(36, 0, 29, 0),
                    child: TallyRow(
                      category: TallyCategory(
                          id: 1, name: name, unit: unit, dailyLimit: number,
                          kind: kind, sortOrder: 0, archived: false),
                      count: count,
                      dayLogged: true,
                      onEdit: () {},
                      onAdd: () {},
                      onRemove: () {},
                    ),
                  ),
                ),
              ),
            ));
            final reason = '$count of $number × $unit $kind';
            expect(tester.takeException(), isNull, reason: reason);
            expect(tester.getSize(find.byType(TallyRow)).width, width - 65);
            heights.add(tester.getSize(find.byType(TallyRow)).height);
            final text = tester.renderObject<RenderParagraph>(find.descendant(
                of: find.byKey(const Key('tallyLabel-1')),
                matching: find.byType(RichText)));
            expect(text.didExceedMaxLines, isFalse, reason: reason);
            wrapWidths.add(text.constraints.maxWidth);
          }
          expect(heights.toSet(), hasLength(1), reason: '$name: $heights');
          // No dots beside the label here: the check alone could rewrap it.
          if (width == 320 && scale == 2) {
            expect(wrapWidths, hasLength(1), reason: '$name: $wrapWidths');
          }
        }
      });
    }

    testWidgets('rows follow the first and last entry of the day',
        (tester) async {
      await db.upsertEntry('2026-12-25', 81.5); // yesterday does not count
      final alcohol = await db.addCategory(name: 'Alcohol', dailyLimit: 0);
      final fruit = await db.addCategory(
          name: 'Fruit', dailyLimit: 3, kind: TallyKind.goal);
      await pumpToday(tester);
      final oil = await cat(0);
      void expectLogged(bool logged) {
        final c = TortoColors.light;
        expect(find.byKey(Key('tallyCheck-$alcohol')),
            logged ? findsOneWidget : findsNothing);
        expect(labelColor(tester, fruit), logged ? c.link : c.towardGoal);
        expect(find.byKey(Key('tallyCheck-$fruit')), findsNothing);
        expect(labelColor(tester, oil.id), c.towardGoal);
      }

      expectLogged(false);
      await tester.tap(find.byKey(Key('tallyPlus-${oil.id}')));
      await tester.pumpAndSettle();
      expectLogged(true);
      await tester.tap(find.byKey(Key('tallyMinus-${oil.id}')));
      await tester.pumpAndSettle();
      expectLogged(false);

      await db.upsertEntry(fixedToday, 81.4);
      await tester.pumpAndSettle();
      expectLogged(true);
      await db.deleteEntry(fixedToday);
      await tester.pumpAndSettle();
      expectLogged(false);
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
                          dayLogged: true,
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
      await db.upsertEntry(fixedToday, 81.4);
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

  // The card with a text field is now only in the List's day sheet; Today has
  // its own (weight_today_panel_test.dart).
  group('weight card of the day sheet', () {
    Future<void> pumpCard(WidgetTester tester) async {
      phoneView(tester);
      final entries = db.watchAllEntries();
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: ListenableBuilder(
            listenable:
                Listenable.merge([useLbsNotifier, decimalSeparatorNotifier]),
            builder: (_, _) => StreamBuilder(
              stream: entries,
              builder: (_, snap) {
                final kg = {
                  for (final e in snap.data ?? const <WeightEntry>[])
                    e.date: e.weightKg,
                };
                return WeightTodayCard(
                  todayKg: kg[fixedToday],
                  fallbackKg: kg['2026-12-25'],
                  useLbs: useLbsNotifier.value,
                  separator: decimalSeparatorNotifier.value,
                  onSave: (v) => db.upsertEntry(fixedToday, v),
                );
              },
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('field is empty without an entry for today', (tester) async {
      await db.upsertEntry('2026-12-25', 81.5); // yesterday only
      await pumpCard(tester);
      expect(fieldText(tester), '');
    });

    testWidgets('+ / − change today by 0.05 and save', (tester) async {
      expect(weightStepHundredths, 5); // owner decision E19
      await db.upsertEntry(fixedToday, 81.4);
      await pumpCard(tester);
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
      await pumpCard(tester);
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
      await pumpCard(tester);
      await tester.tap(find.bySemanticsLabel('Lower weight by 0.05 kg'));
      await tester.pumpAndSettle();
      expect((await db.getEntryForDate(fixedToday))!.weightKg, 81.45);
      expect((await db.getEntryForDate('2026-12-25'))!.weightKg, 81.5);
    });

    testWidgets('typed value with comma is saved; lbs and comma shown',
        (tester) async {
      await pumpCard(tester);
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
      await pumpCard(tester);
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
      await pumpCard(tester);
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
    test('trend weight and change from the EMA', () {
      final entries = [
        for (var d = 1; d <= 10; d++)
          WeightEntry(
              date: '2026-12-${(16 + d).toString().padLeft(2, '0')}',
              weightKg: 90.0 - d * 0.1),
      ];
      final t = computeTodayTrend(entries, fixedToday);
      final trend = calculateTrend(
          {for (final e in entries) e.date: e.weightKg});
      expect(t.trend.latestKg, trend['2026-12-26']);
      expect(t.trend.changeKg,
          closeTo(trend['2026-12-26']! - trend['2026-12-19']!, 1e-9));
      expect(t.trend.days, 7);
      expect(t.todayKg, closeTo(89.0, 1e-9));
    });

    test('no entries and future entries', () {
      final empty = computeTodayTrend(const [], fixedToday);
      expect(empty.trend.latestKg, isNull);
      expect(empty.todayKg, isNull);
      // A future entry must not shape the days before it either.
      final future = computeTodayTrend(const [
        WeightEntry(date: '2026-12-24', weightKg: 82),
        WeightEntry(date: '2026-12-30', weightKg: 70),
      ], fixedToday);
      expect(future.trend.changeKg, isNull);
      expect(future.trend.latestKg, 82);
    });

    TurtleShell shell(WidgetTester tester) =>
        tester.widget(find.byType(TurtleShell));

    /// Writes one weight per day, the last one [endDaysAgo] days before today.
    Future<void> weights(List<double> kg, {int endDaysAgo = 0}) async {
      for (final (i, w) in kg.indexed) {
        await db.upsertEntry(
            dateToString(DateTime(
                2026, 12, 26 - endDaysAgo - (kg.length - 1 - i))),
            w);
      }
    }

    double arrowTurns(WidgetTester tester) => tester
        .widget<AnimatedRotation>(find.byKey(const Key('trendArrow')))
        .turns;

    testWidgets('states: text, arrow and screen reader sentence',
        (tester) async {
      final handle = tester.ensureSemantics();
      final arrow = find.byKey(const Key('trendArrow'));
      await pumpToday(tester);
      expect(find.text('–'), findsOneWidget);
      expect(find.text('Enter your weight below'), findsOneWidget);
      expect(arrow, findsNothing);
      expect(find.text('Trend weight'), findsOneWidget);

      await weights([82]);
      await tester.pumpAndSettle();
      expect(find.text('Starting weight'), findsOneWidget);
      expect(find.text('Trend weight'), findsNothing);
      expect(find.text('82.00 kg'), findsWidgets);
      // First day: nothing to compare with yet, so only the trend weight.
      expect(shell(tester).rateText, isNull);
      expect(
          find.descendant(
              of: find.byType(TurtleShell), matching: find.byType(Text)),
          findsNWidgets(2));
      expect(arrow, findsNothing);
      expect(find.bySemanticsLabel('Starting weight 82.00 kg'), findsOneWidget);
      final firstDaySize = tester.getSize(find.byType(TurtleShell));

      await weights([82, 80.5]);
      await tester.pumpAndSettle();
      expect(find.text('−0.15 kg in 1 day'), findsOneWidget);
      expect(find.text('Trend weight'), findsOneWidget);
      expect(find.text('Starting weight'), findsNothing);
      expect(arrowTurns(tester), 1 / 8);
      expect(tester.getSize(find.byType(TurtleShell)), firstDaySize);
      expect(
          find.bySemanticsLabel(
              'Trend weight 81.85 kg, falling, −0.15 kg in 1 day'),
          findsOneWidget);

      await weights([82, 83.5]);
      await tester.pumpAndSettle();
      expect(find.text('+0.15 kg in 1 day'), findsOneWidget);
      expect(arrowTurns(tester), -1 / 8);

      await weights(List.filled(8, 82));
      await tester.pumpAndSettle();
      expect(find.text('0.00 kg/week'), findsOneWidget);
      expect(arrowTurns(tester), 0);
      expect(
          find.bySemanticsLabel(
              'Trend weight 82.00 kg, steady, 0.00 kg per week'),
          findsOneWidget);

      useLbsNotifier.value = true;
      decimalSeparatorNotifier.value = DecimalSeparator.comma;
      await tester.pumpAndSettle();
      expect(shell(tester).trendText, '180,78 lbs');
      expect(shell(tester).rateText, '0,00 lbs/week');
      handle.dispose();
    });

    testWidgets('stale: only the trend weight stays', (tester) async {
      await weights(List.filled(9, 82), endDaysAgo: 8);
      await pumpToday(tester);
      expect(shell(tester).trendText, '82.00 kg');
      expect(shell(tester).rateText, isNull);
      expect(shell(tester).direction, isNull);
      expect(shell(tester).semanticLabel, 'Trend weight 82.00 kg');
      expect(find.text('Trend weight'), findsOneWidget);
    });

    testWidgets('restart after a break: the starting weight again',
        (tester) async {
      await weights(List.filled(9, 84), endDaysAgo: 8);
      await weights([82]);
      await pumpToday(tester);
      expect(find.text('Starting weight'), findsOneWidget);
      expect(shell(tester).trendText, '82.00 kg');
      expect(shell(tester).semanticLabel, 'Starting weight 82.00 kg');
    });

    testWidgets('the change has the same colour for every goal (E15)',
        (tester) async {
      await weights([for (var d = 0; d < 8; d++) 82.0 - d * 0.2]);
      await pumpToday(tester);
      Color rateColor() => tester
          .widget<Text>(find.text(shell(tester).rateText!))
          .style!
          .color!;
      expect(shell(tester).rateText, startsWith('−'));
      expect(shell(tester).rateText, endsWith('kg/week'));
      expect(rateColor(), const Color(0xFFF7E3B5));

      goalNotifier.value = WeightGoal.gain;
      await tester.pumpAndSettle();
      expect(rateColor(), const Color(0xFFF7E3B5));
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

    testWidgets('name capped at 36, unit at 12; limit 0–20', (tester) async {
      await pumpToday(tester);
      await tester.tap(find.byKey(const Key('addCategory')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('categoryName')), 'A' * 50);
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
      expect(added.name, 'A' * 36);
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

    testWidgets('suggestions: WHO heading, no cappuccino', (tester) async {
      await pumpToday(tester);
      await tester.tap(find.byKey(const Key('addCategory')));
      await tester.pumpAndSettle();
      expect(find.text('Suggestions based on WHO advice'), findsOneWidget);
      expect(find.text('Sugary drinks'), findsOneWidget);
      expect(find.text('Alcohol'), findsOneWidget);
      expect(find.text('Cappuccino'), findsNothing);
    });

    testWidgets('an existing cappuccino category stays as it is',
        (tester) async {
      final id = await db.addCategory(
          name: 'Cappuccino',
          unit: '150 ml',
          dailyLimit: 1,
          presetKey: 'cappuccino');
      await pumpToday(tester);
      await tester.ensureVisible(find.byKey(Key('tallyEdit-$id')));
      await tester.tap(find.byKey(Key('tallyEdit-$id')));
      await tester.pumpAndSettle();
      expect(
          find.text('150 ml ≈ 80 kcal with barista oat milk or whole milk, '
              'no sugar.'),
          findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('categorySave')));
      await tester.tap(find.byKey(const Key('categorySave')));
      await tester.pumpAndSettle();
      final a = (await db.getCategory(id))!;
      expect((a.name, a.unit, a.dailyLimit, a.presetKey),
          ('Cappuccino', '150 ml', 1, 'cappuccino'));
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
        for (final name in ['Sugary drinks', 'Alcohol']) {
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

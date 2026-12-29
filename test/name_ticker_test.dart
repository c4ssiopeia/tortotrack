// The one-pass ticker for category names that are too long for their row.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/table_screen.dart';
import 'package:tortotrack/pages/today_screen.dart';
import 'package:tortotrack/src/theme.dart';
import 'package:tortotrack/widgets/name_ticker.dart';
import 'package:tortotrack/widgets/tally_row.dart';

import 'golden_fonts.dart';
import 'today_test_utils.dart';

const longName = 'Homemade granola with dried fruit xy';

TallyCategory category(String name) => TallyCategory(
    id: 1,
    name: name,
    unit: '50 g',
    dailyLimit: 2,
    sortOrder: 0,
    archived: false);

void main() {
  setUpAll(loadAppFontsAndIcons);

  group('tickerOffset', () {
    // 60 dp too wide: 2 s hold, 2 s scroll, 1.5 s hold, 0.5 s back.
    double at(int ms, [double overflow = 60]) =>
        tickerOffset(Duration(milliseconds: ms), overflow);

    test('stands, scrolls at constant speed, pauses, returns, rests', () {
      expect(at(0), 0);
      expect(at(2000), 0);
      expect(at(2500), closeTo(15, 1e-6));
      expect(at(3000), closeTo(30, 1e-6));
      expect(at(4000), 60);
      expect(at(5500), 60);
      expect(at(5750), inExclusiveRange(0, 60));
      expect(at(6000), 0);
      expect(at(60000), 0);
      expect(tickerPassDuration(60), const Duration(seconds: 6));
    });

    test('a long way is faster, never longer than 2.8 s', () {
      expect(at(4800, 84), 84); // 84 dp at 30 dp/s = 2.8 s
      expect(at(4700, 84), lessThan(84));
      expect(at(3400, 280), closeTo(140, 1e-6)); // 100 dp/s
      expect(at(4800, 280), 280);
      expect(tickerPassDuration(280), const Duration(milliseconds: 6800));
    });

    test('nothing to scroll: never moves', () {
      for (final ms in [0, 2500, 9000]) {
        expect(at(ms, 0), 0);
        expect(at(ms, -5), 0);
      }
    });
  });

  /// How far the name with [text] is scrolled right now.
  double shift(WidgetTester tester, [String text = longName]) {
    final t = tester.widget<Transform>(find
        .ancestor(of: find.text(text), matching: find.byType(Transform))
        .first);
    return -t.transform.getTranslation().x;
  }

  Future<void> run(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  group('row', () {
    Widget app(String name,
            {int count = 0,
            double width = 350,
            double scale = 1,
            bool still = false,
            VoidCallback? onEdit}) =>
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(
                disableAnimations: still,
                textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              // Scrolls like the pages do: a row takes the height it needs.
              body: SingleChildScrollView(
                child: SizedBox(
                  width: width,
                  child: TallyRow(
                    category: category(name),
                    count: count,
                    dayLogged: true,
                    onEdit: onEdit ?? () {},
                    onAdd: () {},
                    onRemove: () {},
                  ),
                ),
              ),
            ),
          ),
        );

    testWidgets('a name that fits: one text with the chevron, no movement',
        (tester) async {
      await tester.pumpWidget(app('Tea'));
      expect(find.byType(ShaderMask), findsNothing);
      expect(find.textContaining('Tea', findRichText: true), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('one pass; chevron and row height stay the same',
        (tester) async {
      await tester.pumpWidget(app(longName));
      final chevron = tester.getRect(find.byIcon(Icons.chevron_right));
      final height = tester.getSize(find.byType(TallyRow)).height;
      final window = tester.getRect(find.byType(ShaderMask));
      expect(chevron.left, greaterThanOrEqualTo(window.right));
      void unchanged() {
        expect(tester.getRect(find.byIcon(Icons.chevron_right)), chevron);
        expect(tester.getSize(find.byType(TallyRow)).height, height);
      }

      await run(tester, 1900);
      expect(shift(tester), 0);
      unchanged();
      await run(tester, 1100); // 1 s into the scroll
      expect(shift(tester), closeTo(tickerSpeed, 3.1));
      unchanged();

      final full = (tester.renderObject(find.descendant(
              of: find.text(longName), matching: find.byType(RichText)))
          as RenderParagraph)
          .getMaxIntrinsicWidth(double.infinity);
      final overflow = full.ceilToDouble() - window.width;
      await run(tester, (overflow / tickerSpeed * 1000).round() - 1000 + 500);
      expect(shift(tester), closeTo(overflow, 1.5)); // the end shows
      unchanged();

      await tester.pumpAndSettle();
      expect(shift(tester), 0);
      expect(tester.hasRunningAnimations, isFalse);
      unchanged();
    });

    testWidgets('a rebuild neither restarts nor disturbs the pass',
        (tester) async {
      await tester.pumpWidget(app(longName));
      await run(tester, 3000);
      final before = shift(tester);
      expect(before, greaterThan(0));
      await tester.pumpWidget(app(longName, count: 1));
      expect(shift(tester), before);
      await tester.pumpAndSettle();
      await tester.pumpWidget(app(longName, count: 2));
      await run(tester, 4000);
      expect(shift(tester), 0);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('renamed during the pass: the new name starts its own pass',
        (tester) async {
      await tester.pumpWidget(app(longName));
      await run(tester, 3000);
      const other = 'Another quite long category name abc';
      await tester.pumpWidget(app(other));
      await run(tester, 1900);
      expect(shift(tester, other), 0);
      await run(tester, 1100);
      expect(shift(tester, other), greaterThan(0));
      await tester.pumpAndSettle();
      expect(shift(tester, other), 0);
    });

    testWidgets('a short name renamed to a long one gets its pass',
        (tester) async {
      await tester.pumpWidget(app('Tea'));
      await run(tester, 1000);
      await tester.pumpWidget(app(longName));
      await run(tester, 3000);
      expect(shift(tester), greaterThan(0));
      await tester.pumpAndSettle();
      expect(shift(tester), 0);
    });

    testWidgets('renamed with animations off: no movement', (tester) async {
      await tester.pumpWidget(app('Tea', still: true));
      await tester.pumpWidget(app(longName, still: true));
      await run(tester, 1000);
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byType(ShaderMask), findsNothing);
    });

    testWidgets('hidden tab (tickers muted): the pass waits until it shows',
        (tester) async {
      Widget tab(bool shown) => TickerMode(enabled: shown, child: app(longName));
      await tester.pumpWidget(tab(false));
      await run(tester, 9000);
      expect(shift(tester), 0);
      await tester.pumpWidget(tab(true));
      await run(tester, 1900);
      expect(shift(tester), 0);
      await run(tester, 1100);
      expect(shift(tester), greaterThan(0));
      await tester.pumpAndSettle();
    });

    testWidgets('removed during the pass: nothing keeps running',
        (tester) async {
      await tester.pumpWidget(app(longName));
      await run(tester, 3000);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('animations off: more lines, no movement, chevron visible',
        (tester) async {
      await tester.pumpWidget(app(longName, still: true));
      expect(find.byType(ShaderMask), findsNothing);
      final two = tester.getSize(find.text(longName)).height;
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(app(longName, still: true, width: 900));
      final one = tester
          .getSize(find.textContaining(longName, findRichText: true))
          .height;
      expect(two, greaterThan(one * 1.5));
    });

    testWidgets('animations switched off during the pass: stops',
        (tester) async {
      await tester.pumpWidget(app(longName));
      await run(tester, 3000);
      await tester.pumpWidget(app(longName, still: true));
      await run(tester, 1000); // the app's own theme change is over
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('animations switched back on: no late pass', (tester) async {
      await tester.pumpWidget(app(longName, still: true));
      await tester.pumpWidget(app(longName));
      await run(tester, 3500);
      expect(shift(tester), 0);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('tap on the moving name opens the edit view; read out once',
        (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(app(longName, onEdit: () => taps++));
      await run(tester, 3000);
      await tester.tapAt(tester.getCenter(find.byType(ShaderMask)));
      expect(taps, 1);
      expect(find.bySemanticsLabel('Edit $longName'), findsOneWidget);
      expect(find.bySemanticsLabel(longName), findsNothing);
      handle.dispose();
    });

    // 320 and 390 dp screens: 2 x 20 dp page, 16 + 9 dp card insets.
    for (final screen in [320.0, 390.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('moves for less than 5 s: $screen dp, x$scale',
            (tester) async {
          await tester.pumpWidget(
              app(longName, width: screen - 65, scale: scale));
          var ms = 0;
          var firstMove = 0;
          var lastMove = 0;
          var before = 0.0;
          for (; ms < 9000; ms += 20) {
            await tester.pump(const Duration(milliseconds: 20));
            final now = shift(tester);
            if (now != before) {
              if (firstMove == 0) firstMove = ms;
              lastMove = ms;
            }
            before = now;
          }
          expect(firstMove, inInclusiveRange(2000, 2100));
          expect(lastMove - firstMove, inInclusiveRange(2000, 4820));
          expect(before, 0);
        });

        testWidgets('animations off, full name: $screen dp, x$scale',
            (tester) async {
          for (final name in [longName, 'W' * 36]) {
            await tester.pumpWidget(app(name,
                width: screen - 65, scale: scale, still: true));
            expect(tester.takeException(), isNull);
            final text = find.text(name);
            final p = tester.renderObject<RenderParagraph>(find.descendant(
                of: text, matching: find.byType(RichText)));
            expect(p.maxLines, isNull);
            expect(p.didExceedMaxLines, isFalse);
            // The row has grown with it and keeps its 6 dp.
            final row = tester.getRect(find.byType(TallyRow));
            expect(tester.getRect(text).top, greaterThanOrEqualTo(row.top + 6));
            expect(
                tester.getRect(find.byKey(const Key('tallyLabel-1'))).bottom,
                lessThanOrEqualTo(row.bottom - 6));
            expect(find.byIcon(Icons.chevron_right), findsOneWidget);
          }
        });
      }
    }

    testWidgets('a normal row is exactly 60 dp high', (tester) async {
      for (final name in ['Tea', longName]) {
        await tester.pumpWidget(app(name));
        expect(tester.getSize(find.byType(TallyRow)).height, 60);
      }
    });

    testWidgets('320 dp and 200 % text: no overflow', (tester) async {
      for (final still in [false, true]) {
        await tester.pumpWidget(
            app(longName, width: 255, scale: 2, still: still));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('pages', () {
    late AppDatabase db;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      resetPrefs();
      monthNotifier.value = DateTime(2026, 12);
      db = newTestDb();
    });
    tearDown(resetPrefs);

    Future<int> pumpApp(WidgetTester tester) async {
      phoneView(tester);
      final id =
          await db.addCategory(name: longName, unit: '50 g', dailyLimit: 2);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: AppShell(
          today: TodayScreen(database: db, clock: () => fixedNow),
          list: TableScreen(database: db, clock: () => fixedNow),
          graph: const SizedBox(),
        ),
      ));
      return id;
    }

    testWidgets('Today: at app start and on each return, not on a tally tap',
        (tester) async {
      final id = await pumpApp(tester);
      await run(tester, 3500);
      expect(shift(tester), greaterThan(0));
      await tester.pumpAndSettle();
      expect(shift(tester), 0);

      final plus = find.byKey(Key('tallyPlus-$id'));
      await tester.ensureVisible(plus);
      await tester.tap(plus);
      await run(tester, 3500);
      expect(find.text('1 of 2 × 50 g'), findsOneWidget);
      expect(shift(tester), 0);

      await tester.tap(find.widgetWithText(Tab, 'Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Today'));
      await run(tester, 3500);
      expect(shift(tester), greaterThan(0));
      await tester.pumpAndSettle();
      await closeTestDb(tester, db);
    });

    testWidgets('below the fold: waits, runs when scrolled into view, once',
        (tester) async {
      phoneView(tester);
      for (var i = 0; i < 6; i++) {
        await db.addCategory(name: 'Extra $i', unit: '1', dailyLimit: 1);
      }
      final id = await pumpApp(tester);
      await run(tester, 4000);
      final row = find.byKey(Key('tallyEdit-$id'));
      expect(tester.getRect(row).top, greaterThan(844));
      expect(shift(tester), 0);
      // Waiting asks for no frames.
      expect(tester.hasRunningAnimations, isFalse);

      Future<void> scroll(double dy) async {
        await tester.drag(
            find.byType(SingleChildScrollView).first, Offset(0, dy));
        await tester.pump();
      }

      await scroll(-2000);
      expect(row.hitTestable(), findsOneWidget);
      await run(tester, 1900); // the rest starts now, not at app start
      expect(shift(tester), 0);
      await run(tester, 1600);
      expect(shift(tester), greaterThan(0));
      await tester.pumpAndSettle();

      await scroll(2000);
      await tester.pumpAndSettle();
      await scroll(-2000);
      await run(tester, 3500);
      expect(shift(tester), 0);
      await tester.pumpAndSettle();
      await closeTestDb(tester, db);
    });

    testWidgets('below the fold and page left before: nothing keeps running',
        (tester) async {
      for (var i = 0; i < 6; i++) {
        await db.addCategory(name: 'Extra $i', unit: '1', dailyLimit: 1);
      }
      await pumpApp(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Settings'));
      await tester.pumpAndSettle();
      expect(find.text(longName), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
      await closeTestDb(tester, db);
    });

    testWidgets('day sheet: on opening', (tester) async {
      await pumpApp(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'List'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thu, Dec 24'));
      await run(tester, 3500);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(shift(tester), greaterThan(0));
      await tester.pumpAndSettle();
      expect(shift(tester), 0);
      await closeTestDb(tester, db);
    });
  });
}

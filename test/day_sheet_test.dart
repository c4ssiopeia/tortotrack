// Day sheet of the List (v0.6.1, E22), the 03:00 day start on Today (E23)
// and the sweets examples (E24).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/database/schema.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/table_screen.dart';
import 'package:tortotrack/pages/today_screen.dart';
import 'package:tortotrack/src/tally_presets.dart';
import 'package:tortotrack/src/theme.dart';
import 'package:tortotrack/widgets/day_sheet.dart';

import 'golden_fonts.dart';
import 'today_test_utils.dart';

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

/// Innermost first child of [e]; its [Focus.maybeOf] is the button's own node.
Element _deepest(Element e) {
  Element? child;
  e.visitChildElements((c) => child ??= c);
  return child == null ? e : _deepest(child!);
}

Future<Database> _openInMemory() =>
    openAppDatabase(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);

/// Signals the deletion to the watchers but reports it as done a second later.
class _SlowDeleteDb extends AppDatabase {
  _SlowDeleteDb() : super(opener: _openInMemory, clock: () => fixedNow);

  @override
  Future<void> deleteEntry(String date) async {
    await super.deleteEntry(date);
    await Future<void>.delayed(const Duration(seconds: 1));
  }
}

class _FailingDeleteDb extends AppDatabase {
  _FailingDeleteDb() : super(opener: _openInMemory, clock: () => fixedNow);

  @override
  Future<void> deleteEntry(String date) async => throw Exception('disk full');
}

void main() {
  // Real glyph widths: the square test font is far wider than the app's.
  setUpAll(loadAppFonts);

  late AppDatabase db;
  setUp(() {
    resetPrefs();
    monthNotifier.value = DateTime(2026, 12);
    db = newTestDb();
  });
  tearDown(resetPrefs);

  Future<List<TallyCategory>> pumpList(WidgetTester tester) async {
    phoneView(tester);
    await seedMockup(db); // weights up to Dec 26, Oil 1 + Nuts 1 today
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(body: TableScreen(database: db, clock: () => fixedNow)),
    ));
    await tester.pumpAndSettle();
    return db.getActiveCategories();
  }

  Future<void> open(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('past row opens the day sheet; + tallies THAT day, not today',
      (tester) async {
    final cats = await pumpList(tester);
    final oil = cats[0];
    expect(rowText(tester, 'Thu, Dec 24'), contains('No tallies'));
    await open(tester, 'Thu, Dec 24');
    expect(find.byKey(const Key('daySheetTitle')), findsOneWidget);
    expect(
        tester.widget<Text>(find.byKey(const Key('daySheetTitle'))).data,
        'Thu, Dec 24');
    expect(
        tester.widget<Text>(find.byKey(const Key('daySheetSubtitle'))).data,
        'Past day — changes update the trend');
    // One row per active category.
    for (final c in cats) {
      expect(find.byKey(Key('tallyPlus-${c.id}')), findsOneWidget);
    }
    await tester.tap(find.byKey(Key('tallyPlus-${oil.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('tallyPlus-${oil.id}')));
    await tester.pumpAndSettle();
    expect((await db.getTalliesForDate('2026-12-24')).single.count, 2);
    // Today keeps its seeded Oil 1.
    final today = await db.getTalliesForDate(fixedToday);
    expect(today.firstWhere((t) => t.categoryId == oil.id).count, 1);
    expect(find.text('2 of 3 × 1 tbsp'), findsOneWidget);
    // The List row behind the sheet updates live.
    expect(rowText(tester, 'Thu, Dec 24'), contains('Oil 2'));
    await tester.tap(find.byKey(const Key('daySheetDone')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('daySheetTitle')), findsNothing);
    await closeTestDb(tester, db);
  });

  testWidgets('goal turned from a limit: the old day keeps its own rule',
      (tester) async {
    final cats = await pumpList(tester);
    final nuts = cats[1];
    for (var i = 0; i < 2; i++) {
      await db.incrementTally('2026-12-23', nuts.id); // 2 of at most 1
    }
    await db.updateCategory(nuts.id,
        name: nuts.name,
        unit: nuts.unit,
        dailyLimit: 1,
        kind: TallyKind.goal);
    await tester.pumpAndSettle();
    final check = find.byKey(Key('tallyCheck-${nuts.id}'));
    expect(rowText(tester, 'Wed, Dec 23'), contains('Nuts 2, over'));
    await open(tester, 'Wed, Dec 23');
    expect(find.text('2 of 1 × 25 g'), findsOneWidget);
    expect(check, findsNothing);
    await tester.tap(find.byKey(const Key('daySheetDone')));
    await tester.pumpAndSettle();
    // A day without tallies yet takes the goal.
    await open(tester, 'Thu, Dec 24');
    await tester.tap(find.byKey(Key('tallyPlus-${nuts.id}')));
    await tester.pumpAndSettle();
    expect(check, findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('12 categories: the sheet scrolls to Done and back to Delete',
      (tester) async {
    for (var i = 0; i < 9; i++) {
      await db.addCategory(name: 'Number $i', dailyLimit: 20);
    }
    await pumpList(tester);
    await open(tester, 'Thu, Dec 24');
    expect(tester.takeException(), isNull);
    for (final key in ['daySheetDone', 'daySheetDelete']) {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(find.byKey(Key(key)).hitTestable(), findsOneWidget);
    }
    await closeTestDb(tester, db);
  });

  testWidgets('− is disabled at 0 and never goes below 0', (tester) async {
    final nuts = (await pumpList(tester))[1];
    await open(tester, 'Wed, Dec 23');
    final minus = find.byKey(Key('tallyMinus-${nuts.id}'));
    expect(tester.widget<InkWell>(find.descendant(
            of: minus, matching: find.byType(InkWell))).onTap,
        isNull);
    await tester.tap(find.byKey(Key('tallyPlus-${nuts.id}')));
    await tester.pumpAndSettle();
    await tester.tap(minus);
    await tester.pumpAndSettle();
    await tester.tap(minus);
    await tester.pumpAndSettle();
    expect(await db.getTalliesForDate('2026-12-23'), isEmpty);
    expect(find.text('0 of 1 × 25 g'), findsOneWidget);
    await closeTestDb(tester, db);
  });

  testWidgets('over-limit on a past day uses that day\'s colour rule',
      (tester) async {
    final nuts = (await pumpList(tester))[1];
    await open(tester, 'Wed, Dec 23');
    await tester.tap(find.byKey(Key('tallyPlus-${nuts.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('tallyPlus-${nuts.id}')));
    await tester.pumpAndSettle();
    expect(find.text('2 of 1 × 25 g'), findsOneWidget);
    expect(
        tester
            .widget<Text>(find.byKey(Key('tallyLabel-${nuts.id}')))
            .style!
            .color,
        TortoColors.light.link);
    expect(rowText(tester, 'Wed, Dec 23'), contains('Nuts 2, over'));
    await closeTestDb(tester, db);
  });

  testWidgets('rows follow the first and last entry of that day',
      (tester) async {
    final alcohol = await db.addCategory(name: 'Alcohol', dailyLimit: 0);
    final fruit = await db.addCategory(
        name: 'Fruit', dailyLimit: 3, kind: TallyKind.goal);
    final oil = (await pumpList(tester)).first;
    await open(tester, 'Wed, Dec 23'); // no weight and no tally yet
    void expectLogged(bool logged) {
      final c = TortoColors.light;
      expect(find.byKey(Key('tallyCheck-$alcohol')),
          logged ? findsOneWidget : findsNothing);
      expect(
          tester
              .widget<Text>(find.byKey(Key('tallyLabel-$fruit')))
              .style!
              .color,
          logged ? c.link : c.towardGoal);
    }

    expectLogged(false);
    await tester.tap(find.byKey(Key('tallyPlus-${oil.id}')));
    await tester.pumpAndSettle();
    expectLogged(true);
    await tester.tap(find.byKey(Key('tallyMinus-${oil.id}')));
    await tester.pumpAndSettle();
    expectLogged(false);
    await db.upsertEntry('2026-12-23', 81.5);
    await tester.pumpAndSettle();
    expectLogged(true);
    await db.deleteEntry('2026-12-23');
    await tester.pumpAndSettle();
    expectLogged(false);
    await closeTestDb(tester, db);
  });

  testWidgets('today\'s row says "Today"; future days are not listed or opened',
      (tester) async {
    await pumpList(tester);
    expect(find.text('Today · Sat, Dec 26'), findsOneWidget);
    expect(find.text('Sun, Dec 27'), findsNothing);
    final ctx = tester.element(find.byType(TableScreen));
    // ignore: unawaited_futures
    showDaySheet(ctx,
        database: db, day: DateTime(2026, 12, 27), today: DateTime(2026, 12, 26));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('daySheetTitle')), findsNothing);
    await open(tester, 'Today · Sat, Dec 26');
    expect(
        tester.widget<Text>(find.byKey(const Key('daySheetTitle'))).data,
        'Sat, Dec 26');
    expect(
        tester.widget<Text>(find.byKey(const Key('daySheetSubtitle'))).data,
        'Today');
    await closeTestDb(tester, db);
  });

  testWidgets('rows have no chevron (E29); rows without weight show a muted "+"',
      (tester) async {
    await pumpList(tester);
    // Owner decision E29: no chevron on List rows, but every listed
    // (= today or past) row is still tappable.
    for (final label in ['Today · Sat, Dec 26', 'Thu, Dec 24', 'Wed, Dec 23']) {
      final row = find
          .ancestor(of: find.text(label), matching: find.byType(InkWell))
          .first;
      expect(find.descendant(of: row, matching: find.byIcon(Icons.chevron_right)),
          findsNothing, reason: label);
      expect(tester.widget<InkWell>(row).onTap, isNotNull, reason: label);
    }
    // The day sheet hides the chevron after category names too.
    await open(tester, 'Thu, Dec 24');
    expect(find.byKey(const Key('daySheetTitle')), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byIcon(Icons.chevron_right)),
        findsNothing);
    await tester.tap(find.byKey(const Key('daySheetDone')));
    await tester.pumpAndSettle();
    // Seeded weights end on Dec 26; days without one invite adding it.
    final add = find.byKey(const Key('listRowAdd'));
    expect(add, findsWidgets);
    expect(tester.widget<Text>(add.first).style!.color,
        TortoColors.light.textMuted);
    await closeTestDb(tester, db);
  });

  testWidgets('archived category on the logical today: count only, no −/+',
      (tester) async {
    final oil = (await db.getActiveCategories())[0];
    await pumpList(tester); // seeds Oil 1 today
    await db.archiveCategory(oil.id);
    await tester.pumpAndSettle();
    await open(tester, 'Today · Sat, Dec 26');
    expect(find.textContaining('· archived', findRichText: true),
        findsOneWidget);
    expect(find.text('1 of 3 × 1 tbsp'), findsOneWidget);
    expect(find.byKey(Key('tallyPlus-${oil.id}')), findsNothing);
    expect(find.byKey(Key('tallyMinus-${oil.id}')), findsNothing);
    expect(find.byKey(const Key('daySheetError')), findsNothing);
    await closeTestDb(tester, db);
  });

  testWidgets('weight: editable for a past day, range validated inline',
      (tester) async {
    await pumpList(tester);
    // Dec 23 has no weight in the mockup data (index 21 missing).
    await open(tester, 'Wed, Dec 23');
    final field = find.byKey(const Key('daySheetWeight'));
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    await tester.enterText(field, '15');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(await db.getEntryForDate('2026-12-23'), isNull);
    expect(find.byKey(const Key('weightInlineError')), findsOneWidget);
    expect(find.textContaining('between 20.00 and 500.00 kg'), findsOneWidget);

    await tester.enterText(field, '81,35');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect((await db.getEntryForDate('2026-12-23'))!.weightKg, 81.35);
    expect(find.byKey(const Key('weightInlineError')), findsNothing);
    // − steps 0.05 from the stored value.
    await tester.tap(find.bySemanticsLabel('Lower weight by 0.05 kg'));
    await tester.pumpAndSettle();
    expect((await db.getEntryForDate('2026-12-23'))!.weightKg,
        closeTo(81.30, 1e-9));
    expect(rowText(tester, 'Wed, Dec 23'), contains('81.30'));
    await closeTestDb(tester, db);
  });

  group('Delete', () {
    final deleteButton = find.byKey(const Key('daySheetDelete'));
    final sheetTitle = find.byKey(const Key('daySheetTitle'));
    const day = '2026-12-24';

    Future<void> openDialog(WidgetTester tester) async {
      await tester.ensureVisible(deleteButton);
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    }

    Future<void> choose(WidgetTester tester, String text) async {
      await tester.tap(find.widgetWithText(TextButton, text));
      await tester.pumpAndSettle();
    }

    testWidgets('top right beside the title: bin icon and "Delete"',
        (tester) async {
      await pumpList(tester);
      await open(tester, 'Thu, Dec 24');
      final r = tester.getRect(deleteButton);
      final title = tester.getRect(sheetTitle);
      expect(r.height, greaterThanOrEqualTo(48));
      expect(r.width, greaterThanOrEqualTo(48));
      expect(r.left, greaterThanOrEqualTo(title.right));
      expect(r.center.dy, moreOrLessEquals(title.center.dy, epsilon: 1));
      // The word ends where the cards below end.
      final word = find.text('Delete');
      expect(tester.getRect(word).right,
          moreOrLessEquals(
              tester.getRect(find.byKey(const Key('daySheetDone'))).right,
              epsilon: 1));
      expect(
          find.descendant(
              of: deleteButton, matching: find.byIcon(Icons.delete_outline)),
          findsOneWidget);
      final button = tester.widget<TextButton>(deleteButton);
      expect(button.style!.foregroundColor!.resolve({}),
          TortoColors.light.awayFromGoal);
      await closeTestDb(tester, db);
    });

    for (final brightness in Brightness.values) {
      testWidgets('320 dp, 200 % text, ${brightness.name}: no overflow, '
          'Delete stays top right', (tester) async {
        await seedMockup(db);
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: buildTheme(brightness),
          home: MediaQuery(
            data: const MediaQueryData(
                size: Size(320, 640), textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: DaySheet(
                  database: db,
                  day: DateTime(2026, 12, 24),
                  today: fixedNow),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final r = tester.getRect(deleteButton);
        final title = tester.getRect(sheetTitle);
        expect(title.left, 20);
        expect(r.left, greaterThanOrEqualTo(title.right));
        expect(r.right, 300);
        // At most two lines ("Thu," / "Dec 24").
        expect(title.height, lessThan(3 * 44));
        await openDialog(tester);
        expect(tester.takeException(), isNull);
        await closeTestDb(tester, db);
      });
    }

    testWidgets('only shown when the day has something to delete',
        (tester) async {
      final oil = (await pumpList(tester))[0];
      await open(tester, 'Wed, Dec 23'); // no weight, no tallies
      final handle = tester.ensureSemantics();

      Future<void> expectShown(bool shown) async {
        final found = shown ? findsOneWidget : findsNothing;
        expect(deleteButton.hitTestable(), found);
        expect(find.semantics.byLabel('Delete entries of Wed, Dec 23'), found);
        expect(Visibility.of(tester.element(find.text('Delete'))), shown);
        // Keyboard: Tab through the whole sheet.
        final button = tester.element(deleteButton);
        var focused = false;
        for (var i = 0; i < 40 && !focused; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          button.visitChildElements((e) {
            focused |= Focus.maybeOf(_deepest(e))?.hasPrimaryFocus ?? false;
          });
        }
        expect(focused, shown);
        // A tap where the button is, or would be.
        await tester.tapAt(tester.getCenter(deleteButton));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), found);
        if (shown) {
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
        }
      }

      await expectShown(false);
      await tester.tap(find.byKey(Key('tallyPlus-${oil.id}')));
      await tester.pumpAndSettle();
      await expectShown(true);
      await tester.tap(find.byKey(Key('tallyMinus-${oil.id}')));
      await tester.pumpAndSettle();
      await expectShown(false);
      handle.dispose();
      await closeTestDb(tester, db);
    });

    testWidgets('+ and − stay under the finger at the first and last entry',
        (tester) async {
      const emptyDay = '2026-12-23'; // no weight, no tallies
      final cats = await pumpList(tester);
      await open(tester, 'Wed, Dec 23');
      final plus = find.byKey(Key('tallyPlus-${cats[0].id}'));
      final minus = find.byKey(Key('tallyMinus-${cats[0].id}'));

      final plusAt = tester.getCenter(plus);
      for (var i = 1; i <= 2; i++) {
        await tester.tapAt(plusAt);
        await tester.pumpAndSettle();
        expect(tester.getCenter(plus), plusAt);
        final t = (await db.getTalliesForDate(emptyDay)).single;
        expect((t.categoryId, t.count), (cats[0].id, i));
      }

      final minusAt = tester.getCenter(minus);
      for (var i = 0; i < 3; i++) { // once more than there are tallies
        await tester.tapAt(minusAt);
        await tester.pumpAndSettle();
        expect(tester.getCenter(minus), minusAt);
      }
      expect(await db.getTalliesForDate(emptyDay), isEmpty);
      expect(sheetTitle, findsOneWidget);
      await tester.tapAt(plusAt);
      await tester.pumpAndSettle();
      expect((await db.getTalliesForDate(emptyDay)).single.categoryId,
          cats[0].id);
      await closeTestDb(tester, db);
    });

    testWidgets('weight only: keeps the tallies, closes, List updates',
        (tester) async {
      final oil = (await pumpList(tester))[0];
      await db.incrementTally(day, oil.id);
      await tester.pumpAndSettle();
      await open(tester, 'Thu, Dec 24');
      await openDialog(tester);
      expect(find.text('Delete Thu, Dec 24?'), findsOneWidget);
      expect(await db.getEntryForDate(day), isNotNull);
      await choose(tester, 'Weight only');
      expect(await db.getEntryForDate(day), isNull);
      expect((await db.getTalliesForDate(day)).single.count, 1);
      expect(sheetTitle, findsNothing);
      expect(find.byType(TableScreen), findsOneWidget);
      expect(rowText(tester, 'Thu, Dec 24'), contains('Oil 1'));
      // An estimate instead of the weight.
      expect(rowText(tester, 'Thu, Dec 24'), contains('~'));
      await closeTestDb(tester, db);
    });

    testWidgets('weight and tallies: that day is empty, others untouched',
        (tester) async {
      final oil = (await pumpList(tester))[0];
      await db.incrementTally(day, oil.id);
      await tester.pumpAndSettle();
      await open(tester, 'Thu, Dec 24');
      await openDialog(tester);
      await choose(tester, 'Weight and tallies');
      expect(await db.getEntryForDate(day), isNull);
      expect(await db.getTalliesForDate(day), isEmpty);
      expect(await db.getTalliesForDate(fixedToday), hasLength(2));
      expect(await db.getEntryForDate('2026-12-25'), isNotNull);
      expect(sheetTitle, findsNothing);
      expect(rowText(tester, 'Thu, Dec 24'), contains('No tallies'));
      await closeTestDb(tester, db);
    });

    testWidgets('Cancel and tapping outside delete nothing', (tester) async {
      final oil = (await pumpList(tester))[0];
      await db.incrementTally(day, oil.id);
      await tester.pumpAndSettle();
      await open(tester, 'Thu, Dec 24');
      await openDialog(tester);
      await choose(tester, 'Cancel');
      await openDialog(tester);
      await tester.tapAt(const Offset(5, 5)); // the dialog's barrier
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(await db.getEntryForDate(day), isNotNull);
      expect(await db.getTalliesForDate(day), hasLength(1));
      expect(sheetTitle, findsOneWidget);
      // The sheet still saves after a cancelled dialog.
      await tester.tap(find.byKey(Key('tallyPlus-${oil.id}')));
      await tester.tap(find.bySemanticsLabel('Lower weight by 0.05 kg'));
      await tester.pumpAndSettle();
      expect((await db.getTalliesForDate(day)).single.count, 2);
      expect((await db.getEntryForDate(day))!.weightKg, closeTo(81.25, 1e-9));
      await closeTestDb(tester, db);
    });

    testWidgets('only a weight / only tallies: a single matching choice',
        (tester) async {
      final oil = (await pumpList(tester))[0];
      await open(tester, 'Thu, Dec 24'); // weight, no tallies
      await openDialog(tester);
      expect(find.text('Weight only'), findsNothing);
      expect(find.text('Weight and tallies'), findsNothing);
      expect(find.text('Delete tallies'), findsNothing);
      await choose(tester, 'Delete weight');
      expect(await db.getEntryForDate(day), isNull);

      await db.incrementTally('2026-12-23', oil.id);
      await tester.pumpAndSettle();
      await open(tester, 'Wed, Dec 23'); // tallies, no weight
      await openDialog(tester);
      expect(find.text('Delete weight'), findsNothing);
      await choose(tester, 'Delete tallies');
      expect(await db.getTalliesForDate('2026-12-23'), isEmpty);
      expect(sheetTitle, findsNothing);
      await closeTestDb(tester, db);
    });

    // The weight field saves when it loses focus; none of the focus changes
    // around the dialog and the closing sheet may bring the weight back.
    for (final typed in [null, '79.5', '15']) {
      testWidgets('focused weight field (typed: $typed) does not recreate the '
          'deleted weight', (tester) async {
        await pumpList(tester);
        await open(tester, 'Thu, Dec 24');
        final field = find.byKey(const Key('daySheetWeight'));
        await tester.showKeyboard(field);
        if (typed != null) await tester.enterText(field, typed);
        await tester.pump();
        await openDialog(tester);
        await choose(tester, 'Delete weight');
        expect(sheetTitle, findsNothing);
        await tester.pump(const Duration(seconds: 1));
        expect(await db.getEntryForDate(day), isNull);
        await closeTestDb(tester, db);
      });
    }

    // Worst case: the sheet is still open when the List already shows the
    // deletion, so the field's old text now differs from the stored value.
    for (final step in [false, true]) {
      testWidgets('slow delete: ${step ? 'a − tap' : 'losing focus'} while the '
          'sheet closes saves nothing', (tester) async {
        db = _SlowDeleteDb();
        await pumpList(tester);
        await open(tester, 'Thu, Dec 24');
        await tester.showKeyboard(find.byKey(const Key('daySheetWeight')));
        await tester.pump();
        await openDialog(tester);
        await tester.tap(find.text('Delete weight'));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(sheetTitle, findsOneWidget); // deleted, not closed yet
        expect(await db.getEntryForDate(day), isNull);
        if (step) {
          await tester.tap(find.bySemanticsLabel('Lower weight by 0.05 kg'));
        }
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(sheetTitle, findsNothing);
        expect(await db.getEntryForDate(day), isNull);
        await closeTestDb(tester, db);
      });
    }

    testWidgets('failed delete: message, sheet stays, saving works again',
        (tester) async {
      db = _FailingDeleteDb();
      await pumpList(tester);
      await open(tester, 'Thu, Dec 24');
      await openDialog(tester);
      await choose(tester, 'Delete weight');
      expect(sheetTitle, findsOneWidget);
      expect(find.text('Could not delete. Please try again.'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Lower weight by 0.05 kg'));
      await tester.pumpAndSettle();
      expect((await db.getEntryForDate(day))!.weightKg, closeTo(81.25, 1e-9));
      await closeTestDb(tester, db);
    });

    testWidgets('a typed, unsaved weight is saved first and then offered',
        (tester) async {
      final oil = (await pumpList(tester))[0];
      await db.incrementTally('2026-12-23', oil.id);
      await tester.pumpAndSettle();
      await open(tester, 'Wed, Dec 23'); // no weight yet
      await tester.enterText(find.byKey(const Key('daySheetWeight')), '80.5');
      await tester.pump();
      await openDialog(tester);
      expect(find.text('Weight and tallies'), findsOneWidget);
      await choose(tester, 'Cancel');
      expect((await db.getEntryForDate('2026-12-23'))!.weightKg, 80.5);
      await openDialog(tester);
      await choose(tester, 'Weight and tallies');
      expect(await db.getEntryForDate('2026-12-23'), isNull);
      expect(await db.getTalliesForDate('2026-12-23'), isEmpty);
      await closeTestDb(tester, db);
    });

    testWidgets('today: archived tallies are kept and the dialog says so',
        (tester) async {
      final cats = await pumpList(tester); // Oil 1 + Nuts 1 today
      await db.archiveCategory(cats[0].id);
      await tester.pumpAndSettle();
      await open(tester, 'Today · Sat, Dec 26');
      await openDialog(tester);
      expect(find.textContaining('archived categories stay'), findsOneWidget);
      await choose(tester, 'Weight and tallies');
      expect(await db.getEntryForDate(fixedToday), isNull);
      expect((await db.getTalliesForDate(fixedToday)).single.categoryId,
          cats[0].id);
      // Nothing left that could be deleted today.
      await open(tester, 'Today · Sat, Dec 26');
      expect(deleteButton.hitTestable(), findsNothing);
      await closeTestDb(tester, db);
    });

    // The dialog's promise counts, whatever the clock says when it is kept.
    for (final (title, choice) in [
      ('weight and tallies', 'Weight and tallies'),
      ('tallies only', 'Delete tallies'),
    ]) {
      testWidgets('opened 02:50, deleted 03:05, $title: archived tallies stay',
          (tester) async {
        phoneView(tester);
        var now = DateTime(2026, 12, 27, 2, 50); // logical day Dec 26
        db = AppDatabase(opener: _openInMemory, clock: () => now);
        final cats = await db.getActiveCategories();
        for (final c in cats.take(2)) {
          await db.incrementTally(fixedToday, c.id);
        }
        await db.archiveCategory(cats[0].id);
        if (choice == 'Weight and tallies') {
          await db.upsertEntry(fixedToday, 80);
        }
        await tester.pumpWidget(MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: TableScreen(database: db, clock: () => now)),
        ));
        await tester.pumpAndSettle();
        await open(tester, 'Today · Sat, Dec 26');
        await openDialog(tester);
        expect(find.textContaining('archived categories stay'), findsOneWidget);
        now = DateTime(2026, 12, 27, 3, 5);
        await choose(tester, choice);
        expect(await db.getEntryForDate(fixedToday), isNull);
        expect((await db.getTalliesForDate(fixedToday)).single.categoryId,
            cats[0].id);
        await closeTestDb(tester, db);
      });
    }

    testWidgets('slow delete: tapping + meanwhile adds no tally',
        (tester) async {
      db = _SlowDeleteDb();
      final oil = (await pumpList(tester))[0];
      await open(tester, 'Thu, Dec 24');
      await openDialog(tester);
      await tester.tap(find.text('Delete weight'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(sheetTitle, findsOneWidget); // deleted, not closed yet
      final plus = find.byKey(Key('tallyPlus-${oil.id}'));
      expect(plus.hitTestable(), findsOneWidget);
      await tester.tap(plus);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(sheetTitle, findsNothing);
      expect(await db.getTalliesForDate(day), isEmpty);
      await closeTestDb(tester, db);
    });
  });

  testWidgets('horizontal swipe on a row with a weight switches tabs',
      (tester) async {
    phoneView(tester);
    await seedMockup(db);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: AppShell(
        today: const Center(child: Text('today stand-in')),
        list: TableScreen(database: db, clock: () => fixedNow),
        graph: const Center(child: Text('graph stand-in')),
        deleteAllData: () async {},
      ),
    ));
    await tester.pumpAndSettle();
    for (final (dx, target) in [
      (-300.0, 'graph stand-in'),
      (300.0, 'today stand-in'),
    ]) {
      await tester.tap(find.widgetWithText(Tab, 'List'));
      await tester.pumpAndSettle();
      expect(rowText(tester, 'Thu, Dec 24'), contains('81.30'));
      await tester.fling(find.text('Thu, Dec 24'), Offset(dx, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text(target), findsOneWidget);
    }
    expect(await db.getEntryForDate('2026-12-24'), isNotNull);
    await closeTestDb(tester, db);
  });

  testWidgets('archived category with a tally that day is shown, editable',
      (tester) async {
    final oil = (await db.getActiveCategories())[0];
    await db.incrementTally('2026-12-20', oil.id);
    await db.archiveCategory(oil.id);
    await pumpList(tester);
    await open(tester, 'Sun, Dec 20');
    expect(find.textContaining('· archived', findRichText: true),
        findsOneWidget);
    await tester.tap(find.byKey(Key('tallyPlus-${oil.id}')));
    await tester.pumpAndSettle();
    expect((await db.getTalliesForDate('2026-12-20')).single.count, 2);
    // Brought back to 0 it stays in the open sheet (undo a mis-tap).
    await tester.tap(find.byKey(Key('tallyMinus-${oil.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('tallyMinus-${oil.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('tallyPlus-${oil.id}')), findsOneWidget);
    await tester.tap(find.byKey(const Key('daySheetDone')));
    await tester.pumpAndSettle();
    // Not shown on a day without its tallies.
    await open(tester, 'Mon, Dec 21');
    expect(find.byKey(Key('tallyPlus-${oil.id}')), findsNothing);
    await closeTestDb(tester, db);
  });

  group('− to 0, then + again', () {
    const day = '2026-12-24';

    /// Number, kind and count stored for [date] (exactly one entry).
    Future<(int?, TallyKind, int)> stored(String date) async {
      final e = (await db.getTalliesForDate(date)).single;
      return (e.limitAtDay, e.kindAtDay, e.count);
    }

    Future<void> tapKey(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    for (final (title, limit, kind, label) in [
      ('just count', null, TallyKind.count, '0 × 1 tbsp · no limit'),
      ('an old limit', 2, TallyKind.limit, '0 of 2 × 1 tbsp'),
      ('an old goal', 4, TallyKind.goal, '0 of 4 × 1 tbsp'),
    ]) {
      testWidgets('past day keeps its own rule: $title', (tester) async {
        final oil = (await pumpList(tester))[0];
        await db.updateCategory(oil.id,
            name: 'Oil', unit: oil.unit, dailyLimit: limit, kind: kind);
        await db.incrementTally(day, oil.id);
        await db.updateCategory(oil.id,
            name: 'Oil', unit: oil.unit, dailyLimit: 5);
        await tester.pumpAndSettle();
        await open(tester, 'Thu, Dec 24');
        for (var i = 0; i < 2; i++) {
          await tapKey(tester, 'tallyMinus-${oil.id}');
          expect(await db.getTalliesForDate(day), isEmpty);
          // The row announces what + will store.
          expect(find.text(label), findsOneWidget);
          await tapKey(tester, 'tallyPlus-${oil.id}');
          expect(await stored(day), (limit, kind, 1));
        }
        await closeTestDb(tester, db);
      });
    }

    testWidgets('two categories at 0 both get their own rule back',
        (tester) async {
      final [oil, nuts, ...] = await pumpList(tester);
      await db.incrementTally(day, oil.id); // limit 3
      await db.incrementTally(day, nuts.id); // limit 1
      await db.updateCategory(oil.id,
          name: 'Oil', unit: oil.unit, dailyLimit: 5);
      await db.updateCategory(nuts.id,
          name: 'Nuts', unit: nuts.unit, dailyLimit: 2, kind: TallyKind.goal);
      await tester.pumpAndSettle();
      await open(tester, 'Thu, Dec 24');
      await tapKey(tester, 'tallyMinus-${oil.id}');
      await tapKey(tester, 'tallyMinus-${nuts.id}');
      expect(await db.getTalliesForDate(day), isEmpty);
      expect(find.text('0 of 3 × 1 tbsp'), findsOneWidget);
      expect(find.text('0 of 1 × 25 g'), findsOneWidget);
      await tapKey(tester, 'tallyPlus-${oil.id}');
      await tapKey(tester, 'tallyPlus-${nuts.id}');
      expect({
        for (final t in await db.getTalliesForDate(day))
          t.categoryId: (t.limitAtDay, t.kindAtDay, t.count),
      }, {
        oil.id: (3, TallyKind.limit, 1),
        nuts.id: (1, TallyKind.limit, 1),
      });
      await closeTestDb(tester, db);
    });

    testWidgets('an archived category keeps its own rule too', (tester) async {
      final oil = (await db.getActiveCategories())[0];
      await db.updateCategory(oil.id,
          name: 'Oil', unit: oil.unit, dailyLimit: 4, kind: TallyKind.goal);
      await db.incrementTally(day, oil.id);
      await db.updateCategory(oil.id,
          name: 'Oil', unit: oil.unit, dailyLimit: 5);
      await db.archiveCategory(oil.id);
      await pumpList(tester);
      await open(tester, 'Thu, Dec 24');
      await tapKey(tester, 'tallyMinus-${oil.id}');
      expect(await db.getTalliesForDate(day), isEmpty);
      await tapKey(tester, 'tallyPlus-${oil.id}');
      expect(await stored(day), (4, TallyKind.goal, 1));
      await closeTestDb(tester, db);
    });

    testWidgets('fast taps before the sheet rebuilds', (tester) async {
      final oil = (await pumpList(tester))[0];
      await db.incrementTally(day, oil.id); // limit 3
      await db.updateCategory(oil.id,
          name: 'Oil', unit: oil.unit, dailyLimit: 5);
      await tester.pumpAndSettle();
      await open(tester, 'Thu, Dec 24');
      final minus = find.byKey(Key('tallyMinus-${oil.id}'));
      final plus = find.byKey(Key('tallyPlus-${oil.id}'));
      for (final button in [minus, plus, plus, minus, minus, plus]) {
        await tester.tap(button); // no pump in between
      }
      await tester.pumpAndSettle();
      expect(await stored(day), (3, TallyKind.limit, 1));
      await closeTestDb(tester, db);
    });

    testWidgets('no entry when the sheet opened: always the current rule',
        (tester) async {
      final oil = (await pumpList(tester))[0];
      await open(tester, 'Thu, Dec 24');
      await tapKey(tester, 'tallyPlus-${oil.id}');
      await tapKey(tester, 'tallyMinus-${oil.id}');
      await db.updateCategory(oil.id,
          name: 'Oil', unit: oil.unit, dailyLimit: 5, kind: TallyKind.goal);
      await tester.pumpAndSettle();
      await tapKey(tester, 'tallyPlus-${oil.id}');
      expect(await stored(day), (5, TallyKind.goal, 1));
      await closeTestDb(tester, db);
    });

    testWidgets('closing the sheet forgets the removed entry', (tester) async {
      final oil = (await pumpList(tester))[0];
      await db.incrementTally(day, oil.id); // limit 3
      await db.updateCategory(oil.id,
          name: 'Oil', unit: oil.unit, dailyLimit: 5);
      await tester.pumpAndSettle();
      await open(tester, 'Thu, Dec 24');
      await tapKey(tester, 'tallyMinus-${oil.id}');
      await tapKey(tester, 'daySheetDone');
      await open(tester, 'Thu, Dec 24');
      await tapKey(tester, 'tallyPlus-${oil.id}');
      expect(await stored(day), (5, TallyKind.limit, 1));
      await closeTestDb(tester, db);
    });

    // While the day is still today its entry follows the category; from 03:00
    // on it is a past day and keeps its rule.
    for (final (title, removedAt, expected) in [
      ('removed before 03:00: current rule', 2, 5),
      ('removed after 03:00: its own rule', 3, 3),
    ]) {
      testWidgets('sheet opened 02:50, $title', (tester) async {
        phoneView(tester);
        var now = DateTime(2026, 12, 27, 2, 50); // logical day Dec 26
        db = AppDatabase(opener: _openInMemory, clock: () => now);
        final oil = (await db.getActiveCategories())[0];
        await db.incrementTally(fixedToday, oil.id); // limit 3
        await tester.pumpWidget(MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: TableScreen(database: db, clock: () => now)),
        ));
        await tester.pumpAndSettle();
        await open(tester, 'Today · Sat, Dec 26');
        now = DateTime(2026, 12, 27, removedAt, 55);
        await tapKey(tester, 'tallyMinus-${oil.id}');
        await db.updateCategory(oil.id,
            name: 'Oil', unit: oil.unit, dailyLimit: 5);
        now = DateTime(2026, 12, 27, 3, 56);
        await tapKey(tester, 'tallyPlus-${oil.id}');
        expect(await stored(fixedToday), (expected, TallyKind.limit, 1));
        await closeTestDb(tester, db);
      });
    }

    testWidgets('today follows the current category', (tester) async {
      final oil = (await pumpList(tester))[0]; // Oil 1 today, limit 3
      await open(tester, 'Today · Sat, Dec 26');
      await tapKey(tester, 'tallyMinus-${oil.id}');
      await db.updateCategory(oil.id,
          name: 'Oil', unit: oil.unit, dailyLimit: 5);
      await tester.pumpAndSettle();
      await tapKey(tester, 'tallyPlus-${oil.id}');
      final e = (await db.getTalliesForDate(fixedToday))
          .firstWhere((t) => t.categoryId == oil.id);
      expect((e.limitAtDay, e.kindAtDay), (5, TallyKind.limit));
      await closeTestDb(tester, db);
    });
  });

  testWidgets('sweets info view shows the 150 kcal examples (E24)',
      (tester) async {
    final sweets = (await pumpList(tester))[2];
    await open(tester, 'Thu, Dec 24');
    await tester.tap(find.byKey(Key('tallyEdit-${sweets.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Edit category'), findsOneWidget);
    expect(find.byKey(const Key('sweetsHint')), findsOneWidget);
    expect(find.text(sweetsHintLines), findsOneWidget);
    expect(sweetsHintLines.split('\n'), [
      '≈ 1 handful of chips (28 g)',
      '≈ 20 gummy bears',
      '≈ 4–5 squares of chocolate',
      // 1 butter biscuit (Leibniz type) ≈ 8.3 g ≈ 36 kcal: 150 kcal ≈ 4.
      '≈ 4 butter biscuits',
    ]);
    expect(sweetsHintLines, isNot(contains('·')));
    expect(find.textContaining('Pack says kcal? Divide by 150.'),
        findsOneWidget);
    // No extra "Also 1 tally" line (design review v0.6.1 round 2).
    expect(find.textContaining('Also 1 tally'), findsNothing);
    expect(find.textContaining('sandwich cookies'), findsNothing);
    // The built-in category stores no note: the text comes from the code,
    // so existing installs see it too.
    expect(sweets.note, isNull);
    await closeTestDb(tester, db);
  });

  testWidgets('Today at 01:30 tallies onto the previous day and says so',
      (tester) async {
    phoneView(tester);
    final oil = (await db.getActiveCategories())[0];
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(
        body: TodayScreen(
          database: db,
          clock: () => DateTime(2026, 12, 27, 1, 30),
          checkNewLimits: () async => false,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Sat, Dec 26'), findsOneWidget);
    expect(
        find.text('After midnight — this still counts as today until 3:00'),
        findsOneWidget);
    await tester.tap(find.byKey(Key('tallyPlus-${oil.id}')));
    await tester.pumpAndSettle();
    expect((await db.getTalliesForDate('2026-12-26')).single.count, 1);
    expect(await db.getTalliesForDate('2026-12-27'), isEmpty);
    await closeTestDb(tester, db);
  });

  testWidgets('Today at 12:00 shows the date without the night hint',
      (tester) async {
    phoneView(tester);
    await tester.pumpWidget(todayApp(db, checkNewLimits: () async => false));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('todayDate')), findsOneWidget);
    expect(find.byKey(const Key('afterMidnightHint')), findsNothing);
    await closeTestDb(tester, db);
  });
}

// Layout of the Graph's "Days on target" card with the app's real font.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/database/tally_models.dart';
import 'package:tortotrack/pages/graph_screen.dart';
import 'package:tortotrack/src/theme.dart';

import 'golden_fonts.dart';

const longName = 'Homemade granola with dried fruit xy';

CategoryWeek week(int id, String name, int within) => CategoryWeek(
        TallyCategory(
            id: id,
            name: name,
            unit: '',
            dailyLimit: 1,
            sortOrder: id,
            archived: false),
        [
          for (var i = 0; i < 7; i++)
            i < within ? DayLimitState.within : DayLimitState.over,
        ]);

final weeks = [
  week(1, 'Oil and spreads', 1),
  week(2, 'Sweets and snacks', 0),
  week(3, longName, 7),
  week(4, 'Tea', 4),
];

void main() {
  setUpAll(loadAppFonts);

  Future<void> pump(WidgetTester tester,
      {double width = 390, double scale = 1, bool bold = false}) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(
            size: Size(width, 900),
            textScaler: TextScaler.linear(scale),
            boldText: bold),
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: DaysWithinLimitCard(weeks: weeks),
          ),
        ),
      ),
    ));
  }

  /// Left edges of the squares, row by row.
  List<List<double>> squares(WidgetTester tester) {
    final byRow = <double, List<double>>{};
    for (final e in find
        .byWidgetPredicate((w) =>
            w is Container && w.constraints?.maxWidth == 11)
        .evaluate()) {
      final pos = (e.renderObject! as RenderBox).localToGlobal(Offset.zero);
      (byRow[pos.dy] ??= []).add(pos.dx);
    }
    return byRow.values.toList();
  }

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final bold in [false, true]) {
        testWidgets('squares line up: $width dp, x$scale, bold $bold',
            (tester) async {
          await pump(tester, width: width, scale: scale, bold: bold);
          expect(tester.takeException(), isNull);
          final rows = squares(tester);
          expect(rows, hasLength(4));
          for (final r in rows) {
            expect(r, hasLength(7));
            expect(r, rows.first);
          }
          // Right-aligned counts, each on one line.
          final counts = [
            for (final n in [1, 0, 7, 4]) tester.getRect(find.text('$n of 7')),
          ];
          expect({for (final r in counts) r.right}, hasLength(1));
          expect({for (final r in counts) r.height}, hasLength(1));
          expect(counts.first.right, lessThanOrEqualTo(width - 36));
        });
      }
    }
  }

  testWidgets('narrow phone with a large font: squares below the name',
      (tester) async {
    await pump(tester, width: 320, scale: 2);
    final name = tester.getRect(find.text('Tea'));
    final count = tester.getRect(find.text('4 of 7'));
    expect(count.top, greaterThanOrEqualTo(name.bottom));
  });

  testWidgets('full names; a long one takes two lines and the row grows',
      (tester) async {
    await pump(tester);
    expect(find.text('Sweets and snacks'), findsOneWidget);
    final one = tester.getSize(find.text('Tea')).height;
    expect(tester.getSize(find.text(longName)).height, 2 * one);
    final paragraph = tester.renderObject(find.descendant(
        of: find.text(longName), matching: find.byType(RichText)));
    expect((paragraph as dynamic).didExceedMaxLines, isFalse);
  });
}

// Geometry, text fitting and arrow of the turtle panel, with the real fonts.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/src/theme.dart';
import 'package:tortotrack/src/weekly_trend.dart';
import 'package:tortotrack/widgets/turtle_shell.dart';

import 'golden_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> pump(
    WidgetTester tester, {
    String caption = 'Trend weight',
    String number = '82.01 kg',
    String? rate = '−0.70 kg/week',
    TrendDirection? direction = TrendDirection.falling,
    double width = 350,
    double textScale = 1,
    bool disableAnimations = false,
  }) =>
      tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: disableAnimations),
          child: Material(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: TurtleShell(
                    caption: caption,
                    trendText: number,
                    rateText: rate,
                    direction: direction,
                    semanticLabel: 'turtle',
                  ),
                ),
              ),
            ),
          ),
        ),
      ));

  RenderParagraph paragraph(WidgetTester tester, String text) =>
      tester.renderObject(find.descendant(
          of: find.text(text), matching: find.byType(RichText)));

  /// Width of the letters, without the empty space of the centred line.
  double inkWidth(WidgetTester tester, String text) =>
      paragraph(tester, text).getMaxIntrinsicWidth(double.infinity);

  double fontSize(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style!.fontSize!;

  double baselineOf(WidgetTester tester, String text) {
    final p = paragraph(tester, text);
    // Glyph boxes give the line top; the baseline follows from the metrics.
    final painter = TextPainter(
        text: p.text, textDirection: TextDirection.ltr, maxLines: 1)
      ..layout();
    return p.localToGlobal(Offset.zero).dy +
        painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  }

  test('layout: normal, narrow, large text, small text', () {
    final normal = TurtleLayout();
    expect(normal.size, const Size(350, 164));
    expect(normal.centerX, 161);
    expect(normal.shellRight, 306);
    expect(normal.shellBottom, 138);
    expect(normal.captionBaseline, 30);
    expect(normal.numberBaseline, 64);
    expect(normal.rateBaseline, 87);
    expect(normal.noteBaseline, 95);
    expect(normal.hexagonY, 114);
    expect(normal.maxNumberWidth, 176);

    final narrow = TurtleLayout(availableWidth: 280);
    expect(narrow.size, const Size(280, 164));
    expect(narrow.centerX, 161 - 35);
    expect(narrow.shellRight, 306 - 70);
    expect(narrow.maxNumberWidth, closeTo(176 * 220 / 290, 1e-9));

    final large = TurtleLayout(textScale: 2);
    expect(large.captionBaseline, 50);
    expect(large.numberBaseline, 88);
    expect(large.rateBaseline, 124);
    expect(large.hexagonY, 156);
    expect(large.shellBottom, 180);
    expect(large.size.height, 206);

    expect(TurtleLayout(textScale: 0.8).size, normal.size);
    expect(TurtleLayout(availableWidth: 900).size, normal.size);
    expect(TurtleLayout(availableWidth: double.infinity).size, normal.size);
  });

  test('shell half width matches the drawn outline', () {
    for (final layout in [
      TurtleLayout(),
      TurtleLayout(availableWidth: 280, textScale: 2),
    ]) {
      for (var y = 8.0; y < layout.shellBottom; y += 7) {
        final half = layout.shellHalfWidthAt(y);
        for (final side in [-1, 1]) {
          expect(
              layout.shellPath
                  .contains(Offset(layout.centerX + side * (half - 0.5), y)),
              isTrue);
          expect(
              layout.shellPath
                  .contains(Offset(layout.centerX + side * (half + 0.5), y)),
              isFalse);
        }
      }
    }
  });

  testWidgets('texts sit on their baselines', (tester) async {
    await pump(tester);
    expect(baselineOf(tester, 'Trend weight'), closeTo(30, 0.6));
    expect(baselineOf(tester, '82.01 kg'), closeTo(64, 0.6));
    expect(baselineOf(tester, '−0.70 kg/week'), closeTo(87, 0.6));
    expect(tester.getCenter(find.byKey(const Key('trendArrow'))),
        const Offset(161, 114));
    // No weight yet: a note, no arrow. Nothing moves to the middle.
    await pump(tester,
        number: '–', rate: 'Enter your weight below', direction: null);
    expect(baselineOf(tester, 'Trend weight'), closeTo(30, 0.6));
    expect(baselineOf(tester, '–'), closeTo(64, 0.6));
    expect(baselineOf(tester, 'Enter your weight below'), closeTo(95, 0.6));
    expect(find.byKey(const Key('trendArrow')), findsNothing);
    await pump(tester, number: '1102.31 lbs', width: 280); // shrinks
    expect(baselineOf(tester, '1102.31 lbs'), closeTo(64, 0.6));
  });

  for (final (width, scale) in [(350.0, 1.0), (280.0, 1.0), (280.0, 2.0)]) {
    testWidgets('trend weight alone: centred in a shell of the same size, '
        '$width dp, text × $scale', (tester) async {
      await pump(tester, width: width, textScale: scale);
      final size = tester.getSize(find.byType(TurtleShell));
      await pump(tester,
          rate: null, direction: null, width: width, textScale: scale);
      expect(tester.getSize(find.byType(TurtleShell)), size);
      expect(find.byKey(const Key('trendArrow')), findsNothing);
      final layout = TurtleLayout(availableWidth: width, textScale: scale);
      final top = baselineOf(tester, 'Trend weight') -
          0.72 * fontSize(tester, 'Trend weight');
      final above = top - TurtleLayout.shellTop;
      final below = layout.shellBottom - baselineOf(tester, '82.01 kg');
      expect(above, closeTo(below, 1.5));
    });
  }

  // 288 dp is what a 320 dp wide phone leaves for the panel.
  for (final width in [350.0, 288.0, 240.0]) {
    for (final scale in [0.85, 1.0, 1.3, 2.0, 3.0]) {
      testWidgets('"Starting weight" stays inside the shell at $width dp, '
          'text × $scale', (tester) async {
        await pump(tester,
            caption: 'Starting weight',
            rate: null,
            direction: null,
            width: width,
            textScale: scale);
        expect(tester.takeException(), isNull);
        final layout = TurtleLayout(availableWidth: width, textScale: scale);
        final size = fontSize(tester, 'Starting weight');
        final top = baselineOf(tester, 'Starting weight') - 0.72 * size;
        expect(inkWidth(tester, 'Starting weight') / 2 + 4,
            lessThan(layout.shellHalfWidthAt(top)));
        // Large text really is larger, and normal text is not shrunk.
        if (width >= 288) {
          expect(size, scale <= 1.3 ? closeTo(14 * scale, 1e-9)
              : greaterThan(14 * 1.3));
        }
      });
    }
  }

  testWidgets('number: 36 dp, shrinks only when too wide, ignores text size',
      (tester) async {
    await pump(tester);
    expect(fontSize(tester, '82.01 kg'), trendNumberFontSize);
    // The highest weight the app can show still fits the full shell.
    await pump(tester, number: '1102.31 lbs');
    expect(fontSize(tester, '1102.31 lbs'), trendNumberFontSize);
    expect(inkWidth(tester, '1102.31 lbs'), lessThanOrEqualTo(176));
    await pump(tester, number: '1102.31 lbs', width: 280);
    expect(fontSize(tester, '1102.31 lbs'), lessThan(trendNumberFontSize));
    expect(inkWidth(tester, '1102.31 lbs'), closeTo(176 * 220 / 290, 1));
    await pump(tester, textScale: 2);
    expect(fontSize(tester, '82.01 kg'), trendNumberFontSize);
  });

  for (final width in [350.0, 280.0, 240.0]) {
    for (final scale in [0.85, 1.0, 1.3, 2.0, 3.0]) {
      testWidgets('nothing crosses the shell at $width dp, text × $scale',
          (tester) async {
        final layout =
            TurtleLayout(availableWidth: width, textScale: scale);
        for (final (number, rate, direction) in [
          ('1102.31 lbs', '−11.54 lbs in 6 days', TrendDirection.rising),
          ('–', 'Enter your weight below', null),
        ]) {
          await pump(tester,
              number: number,
              rate: rate,
              direction: direction,
              width: width,
              textScale: scale);
          expect(tester.takeException(), isNull);
          expect(tester.getSize(find.byType(TurtleShell)), layout.size);
          for (final text in ['Trend weight', number, rate]) {
            // The narrowest place is at the top of the letters.
            final top =
                baselineOf(tester, text) - 0.72 * fontSize(tester, text);
            expect(inkWidth(tester, text) / 2 + 4,
                lessThan(layout.shellHalfWidthAt(top)),
                reason: text);
          }
        }
      });
    }
  }

  testWidgets('caption and rate follow the text size', (tester) async {
    await pump(tester, textScale: 1.3);
    expect(fontSize(tester, 'Trend weight'), closeTo(14 * 1.3, 1e-9));
    expect(fontSize(tester, '−0.70 kg/week'), closeTo(15 * 1.3, 1e-9));
  });

  testWidgets('arrow turns within 200 ms, or at once without animations',
      (tester) async {
    double angle() => tester
        .widget<RotationTransition>(find.descendant(
            of: find.byKey(const Key('trendArrow')),
            matching: find.byType(RotationTransition)))
        .turns
        .value;
    await pump(tester);
    expect(angle(), 1 / 8);
    await pump(tester, direction: TrendDirection.rising);
    await tester.pump(const Duration(milliseconds: 50));
    expect(angle(), inExclusiveRange(-1 / 8, 1 / 8));
    await tester.pump(const Duration(milliseconds: 151));
    expect(angle(), -1 / 8);
    expect(tester.hasRunningAnimations, isFalse);

    await pump(tester, direction: TrendDirection.rising, disableAnimations: true);
    await pump(tester, direction: TrendDirection.flat, disableAnimations: true);
    await tester.pump();
    expect(angle(), 0);
  });
}

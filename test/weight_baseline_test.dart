// A typed number and its unit must stand on one line, on phones and on Linux:
// the weight on Today (Flutter's own default moved it 4 px down on Linux) and
// the numbers of Suggested limits.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/limits_screen.dart';
import 'package:tortotrack/src/energy_prefs.dart';
import 'package:tortotrack/src/theme.dart';
import 'package:tortotrack/widgets/weight_today_card.dart';

import 'golden_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  double baseline(WidgetTester tester, Finder finder) {
    final box = tester.renderObject<RenderBox>(finder);
    final y = box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!;
    return box.localToGlobal(Offset(0, y)).dy;
  }

  for (final (scale, unit) in [(1.0, 'kg'), (1.0, 'lbs'), (1.3, 'kg')]) {
    testWidgets('number and $unit on one baseline, text x$scale',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: WeightTodayCard(
              todayKg: 81.4,
              fallbackKg: 81,
              useLbs: unit == 'lbs',
              separator: DecimalSeparator.dot,
              onSave: (_) async {},
            ),
          ),
        ),
      ));
      await tester.pump();
      final number = baseline(
          tester,
          find.byWidgetPredicate(
              (w) => w.runtimeType.toString() == '_Editable'));
      final label = baseline(
          tester,
          find.descendant(
              of: find.text(unit), matching: find.byType(RichText)));
      expect(number, moreOrLessEquals(label, epsilon: 0.01));
    },
        variant: const TargetPlatformVariant(
            {TargetPlatform.android, TargetPlatform.linux}));
  }

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('Suggested limits: numbers and units on one baseline, '
        'text x$scale', (tester) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: LimitsScreen(
              deps: LimitsDeps(
                loadTrendKg: () async => 75,
                loadInputs: () async => const EnergyInputs(
                    source: EnergySource.myValue,
                    measuredKcal: 2500,
                    measuredWeightKg: 80),
                saveInputs: (_) async {},
                applyLimits: (_) async {},
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      for (final (key, unit) in [('kcalField', 'kcal'), ('weightField', 'kg')]) {
        final field = find.byKey(Key(key));
        Finder inField(Finder f) => find.descendant(of: field, matching: f);
        final editable = inField(find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == '_Editable'));
        final number = baseline(tester, editable);
        final label = baseline(
            tester,
            find.descendant(
                of: inField(find.text(unit)), matching: find.byType(RichText)));
        expect(number, moreOrLessEquals(label, epsilon: 0.01), reason: key);
        // And the number stands in the middle of its box.
        if (scale == 1) {
          expect(
              tester.getCenter(editable).dy,
              moreOrLessEquals(tester.getCenter(inField(find.byType(TextField))).dy,
                  epsilon: 0.5),
              reason: key);
        }
      }
    },
        variant: const TargetPlatformVariant(
            {TargetPlatform.android, TargetPlatform.linux}));
  }
}

import 'dart:convert';
// Widget tests for package D (limits-and-info): Suggested limits page,
// Settings entries + delete dialog, Why and About pages, external links.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tortotrack/database/tally_models.dart' show TallyKind;
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/about_screen.dart';
import 'package:tortotrack/pages/limits_screen.dart';
import 'package:tortotrack/pages/settings_screen.dart';
import 'package:tortotrack/pages/why_screen.dart';
import 'package:tortotrack/src/energy_prefs.dart';
import 'package:tortotrack/src/limits.dart';
import 'package:tortotrack/src/tally_csv.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:tortotrack/src/theme.dart';
import 'package:tortotrack/widgets/step_button.dart';

import 'golden_fonts.dart';

/// Records what the Suggested limits page does with its I/O.
class FakeLimitsIo {
  FakeLimitsIo({this.trend = 75, EnergyInputs? inputs, this.failApply = false})
    : inputs =
          inputs ??
          const EnergyInputs(
            source: EnergySource.myValue,
            measuredKcal: 2500,
            measuredWeightKg: 80,
          );

  final double? trend;
  final bool failApply;
  EnergyInputs inputs;
  final applied = <SuggestedLimits>[];
  final saved = <EnergyInputs>[];

  LimitsDeps get deps => LimitsDeps(
    loadTrendKg: () async => trend,
    loadInputs: () async => inputs,
    saveInputs: (e) async {
      saved.add(e);
      inputs = e;
    },
    applyLimits: (s) async {
      if (failApply) throw Exception('disk full');
      applied.add(s);
    },
  );
}

Widget _host(Widget page, {Brightness b = Brightness.light}) => MaterialApp(
  theme: buildTheme(b),
  home: Scaffold(body: page),
);

Future<void> _pumpLimits(WidgetTester tester, FakeLimitsIo io) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_host(LimitsScreen(deps: io.deps)));
  await tester.pumpAndSettle();
}

FilledButton _useButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const Key('useLimits')));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    goalNotifier.value = WeightGoal.lose;
    useLbsNotifier.value = false;
    decimalSeparatorNotifier.value = DecimalSeparator.dot;
  });

  group('Suggested limits', () {
    testWidgets('shows the acceptance example: 2025 kcal, 3/1/1', (
      tester,
    ) async {
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      expect(find.text('75.0 kg'), findsOneWidget);
      expect(find.text('2025 kcal'), findsOneWidget);
      // U+2212 MINUS SIGN as in the mockup, not a hyphen.
      expect(find.text('Your daily target: 2425 \u2212 400'), findsOneWidget);
      expect(find.text('3 tallies'), findsOneWidget);
      expect(find.text('1 tally'), findsNWidgets(2));
      expect(find.text('34 g · '), findsOneWidget);
      expect(
        find.textContaining('Your use, adjusted to 75.0 kg: 2425 kcal'),
        findsOneWidget,
      );
    });

    testWidgets('nothing is applied before "Use these limits"', (tester) async {
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      await tester.tap(find.text('Estimate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My value'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Raise deficit'));
      await tester.enterText(find.byKey(const Key('kcalField')), '2600');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(io.applied, isEmpty);
      // Inputs are remembered, but the basis of the limits is untouched.
      expect(io.saved, isNotEmpty);
      expect(io.saved.last.limitsBasisKg, isNull);
      expect(io.saved.last.measuredKcal, 2600);
    });

    testWidgets('"Use these limits" applies and stores the trend as basis', (
      tester,
    ) async {
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      await tester.tap(find.byKey(const Key('useLimits')));
      await tester.pumpAndSettle();
      expect(io.applied, hasLength(1));
      final s = io.applied.single;
      expect(s.targetKcal, 2025);
      expect([s.oilTallies, s.nutsTallies, s.snackTallies], [3, 1, 1]);
      expect(io.saved.last.limitsBasisKg, 75);
      expect(find.textContaining('New limits saved'), findsOneWidget);
    });

    testWidgets('apply error: message, button usable again, basis kept', (
      tester,
    ) async {
      final io = FakeLimitsIo(failApply: true);
      await _pumpLimits(tester, io);
      await tester.tap(find.byKey(const Key('useLimits')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not save the limits'), findsOneWidget);
      expect(_useButton(tester).onPressed, isNotNull);
      expect(io.saved.where((e) => e.limitsBasisKg != null), isEmpty);
    });

    testWidgets('no goal choice here: the page takes the goal from Settings', (
      tester,
    ) async {
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      for (final t in ['Goal', 'Lose', 'Maintain', 'Gain']) {
        expect(find.text(t), findsNothing, reason: t);
      }
      expect(find.text('Eat less by'), findsOneWidget);
      expect(find.text('Eat more by'), findsNothing);

      Future<void> reopen(WeightGoal goal) async {
        goalNotifier.value = goal;
        await tester.pumpWidget(const SizedBox());
        await _pumpLimits(tester, io);
      }

      await reopen(WeightGoal.maintain);
      expect(find.text('Eat less by'), findsNothing);
      expect(find.text('Eat more by'), findsNothing);
      expect(find.text('2425 kcal'), findsOneWidget);

      await reopen(WeightGoal.gain);
      expect(find.text('Eat less by'), findsNothing);
      expect(find.text('Eat more by'), findsOneWidget);
      expect(find.text('Your daily target: 2425 + 300'), findsOneWidget);
      expect(find.text('2725 kcal'), findsOneWidget);
      // Title and button never change; nothing is applied by the setting.
      expect(find.text('Suggested limits'), findsOneWidget);
      expect(find.text('Use these limits'), findsOneWidget);
      expect(io.applied, isEmpty);
    });

    testWidgets('Gain: surplus steps by 50, is saved, applies as goals', (
      tester,
    ) async {
      goalNotifier.value = WeightGoal.gain;
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      await tester.tap(find.byTooltip('Raise surplus'));
      await tester.pumpAndSettle();
      expect(io.inputs.surplusKcal, 350);
      expect(find.text('2775 kcal'), findsOneWidget);
      for (var i = 0; i < 9; i++) {
        await tester.tap(find.byTooltip('Lower surplus'));
        await tester.pump();
      }
      expect(
        tester.widget<Text>(find.byKey(const Key('surplusValue'))).data,
        '0',
      );
      expect(find.textContaining('Oil and nuts become goals'), findsOneWidget);
      await tester.tap(find.byKey(const Key('useLimits')));
      await tester.pumpAndSettle();
      expect(io.applied.single.targetKcal, 2425);
      expect(io.applied.single.oilAndNutsAreGoals, isTrue);
      expect(goalNotifier.value, WeightGoal.gain);
    });

    testWidgets('numbers are saved when typing is done, not on the way', (
      tester,
    ) async {
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      final kcal = find.byKey(const Key('kcalField'));
      await tester.enterText(kcal, '25');
      await tester.pumpAndSettle();
      expect(io.saved, isEmpty);
      await tester.enterText(kcal, '2600');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(io.saved.map((e) => e.measuredKcal), [2600]);

      // Moving on to the next field counts as done, too.
      await tester.enterText(kcal, '2700');
      await tester.showKeyboard(find.byKey(const Key('weightField')));
      await tester.pumpAndSettle();
      expect(io.inputs.measuredKcal, 2700);
      await tester.enterText(find.byKey(const Key('weightField')), '90');
      await tester.tap(find.byKey(const Key('useLimits')));
      await tester.pumpAndSettle();
      expect(io.inputs.measuredWeightKg, 90);
    });

    testWidgets('steppers and pills do not save a half-typed number', (
      tester,
    ) async {
      final io = FakeLimitsIo(
        inputs: const EnergyInputs(
          measuredKcal: 2500,
          measuredWeightKg: 75,
          age: 40,
          deficitKcal: 400,
        ),
      );
      await _pumpLimits(tester, io);
      final kcal = find.byKey(const Key('kcalField'));
      await tester.enterText(kcal, '25');
      await tester.pump();
      await tester.tap(find.byTooltip('Lower deficit'));
      await tester.pumpAndSettle();
      // One step from 400, and the last finished daily use.
      expect((io.inputs.deficitKcal, io.inputs.measuredKcal), (350, 2500));
      await tester.tap(find.text('My value')); // already selected
      await tester.pumpAndSettle();
      expect((io.inputs.deficitKcal, io.inputs.measuredKcal), (350, 2500));
      await tester.enterText(kcal, '2600');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect((io.inputs.deficitKcal, io.inputs.measuredKcal), (350, 2600));
      expect(find.text('2250 kcal'), findsOneWidget);

      // Another energy source takes the field away: that ends the typing.
      await tester.enterText(kcal, '2700');
      await tester.tap(find.text('Estimate'));
      await tester.pumpAndSettle();
      expect((io.inputs.deficitKcal, io.inputs.measuredKcal), (350, 2700));

      // Age, with the other pills.
      await tester.enterText(find.byKey(const Key('ageField')), '55');
      await tester.tap(find.text('Men'));
      await tester.tap(find.text('High'));
      await tester.pumpAndSettle();
      expect(io.inputs.age, 40);
      expect((io.inputs.sex, io.inputs.activity), (Sex.male, Activity.high));
      expect(io.inputs.deficitKcal, 350);
    });

    testWidgets('a stepper does not save a half-typed weight back then', (
      tester,
    ) async {
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      final weight = find.byKey(const Key('weightField'));
      // "78" on the way to "78.5": valid by itself, but not finished.
      await tester.enterText(weight, '78');
      await tester.pump();
      await tester.tap(find.byTooltip('Raise deficit'));
      await tester.pumpAndSettle();
      expect((io.inputs.deficitKcal, io.inputs.measuredWeightKg), (450, 80));
      await tester.enterText(weight, '78.5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect((io.inputs.deficitKcal, io.inputs.measuredWeightKg), (450, 78.5));
    });

    testWidgets('the transparent margin of a stepper reacts, too', (
      tester,
    ) async {
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      final button = find.descendant(
        of: find.byTooltip('Raise deficit'),
        matching: find.byType(StepButton),
      );
      final area = tester.getRect(button);
      final square = tester.getRect(
        find.descendant(of: button, matching: find.byType(InkWell)),
      );
      expect(area.size, const Size(48, 48));
      final edge = Offset(area.center.dx, area.top + 0.5);
      expect(square.contains(edge), isFalse, reason: 'outside the square');
      await tester.tapAt(edge);
      await tester.pumpAndSettle();
      expect(io.inputs.deficitKcal, 450);
      // On the square itself one tap is still one step.
      await tester.tapAt(square.center);
      await tester.pumpAndSettle();
      expect(io.inputs.deficitKcal, 500);
    });

    testWidgets('the age is saved when typing is done', (tester) async {
      final io = FakeLimitsIo(
        inputs: const EnergyInputs(source: EnergySource.estimate, age: 40),
      );
      await _pumpLimits(tester, io);
      final age = find.byKey(const Key('ageField'));
      await tester.enterText(age, '55');
      await tester.pumpAndSettle();
      expect(io.saved, isEmpty);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(io.saved.map((e) => e.age), [55]);
    });

    testWidgets('touch targets are at least 48 dp, at 320 dp and large text', (
      tester,
    ) async {
      await loadAppFonts();
      final semantics = tester.ensureSemantics();
      const inputs = EnergyInputs(
        measuredKcal: 2500,
        measuredWeightKg: 80,
        age: 40,
        deficitKcal: 1000,
      );
      for (final width in [320.0, 390.0]) {
        for (final scale in [1.0, 2.0]) {
          final why = '$width dp, text × $scale';
          tester.view.physicalSize = Size(width, 2400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              theme: buildTheme(Brightness.light),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: LimitsScreen(deps: FakeLimitsIo(inputs: inputs).deps),
              ),
            ),
          );
          await tester.pumpAndSettle();
          void check(Finder f, String name) {
            final size = tester.getSemantics(f).rect.size;
            expect(size.height, greaterThanOrEqualTo(48), reason: '$name $why');
            expect(size.width, greaterThanOrEqualTo(48), reason: '$name $why');
          }

          check(find.bySemanticsLabel('Lower deficit'), '−');
          check(find.bySemanticsLabel('Raise deficit'), '+');
          check(find.text('My value'), 'My value');
          // The transparent edge reacts, too.
          final pill = tester.getSemantics(find.text('Estimate')).rect.size;
          await tester.tapAt(
            tester.getCenter(find.text('Estimate')) +
                Offset(0, pill.height / 2 - 1),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('ageField')), findsOneWidget, reason: why);
          for (final t in ['Women', 'Men', 'Low', 'Medium', 'High']) {
            check(find.text(t), t);
          }
          expect(tester.takeException(), isNull, reason: why);
        }
      }
      semantics.dispose();
    });

    testWidgets('a number typed just before leaving the page is kept', (
      tester,
    ) async {
      final io = FakeLimitsIo();
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => openSuggestedLimits(context, deps: io.deps),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('kcalField')), '2600');
      // A stepper tap in between does not make the page forget it.
      await tester.tap(find.byTooltip('Raise deficit'));
      await tester.tap(find.text('Back to today'));
      await tester.pumpAndSettle();
      expect(find.byType(LimitsScreen), findsNothing);
      expect((io.inputs.measuredKcal, io.inputs.deficitKcal), (2600, 450));
    });

    testWidgets('"Use these limits" returns to the page before', (
      tester,
    ) async {
      final io = FakeLimitsIo();
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => openSuggestedLimits(context, deps: io.deps),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('useLimits')));
      await tester.pumpAndSettle();
      expect(io.applied, hasLength(1));
      expect(find.byType(LimitsScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('a typed number is saved when the app goes to the background', (
      tester,
    ) async {
      final binding = tester.binding;
      addTearDown(
        () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
      );
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      await tester.enterText(find.byKey(const Key('kcalField')), '2600');
      // The keyboard changes the insets, a system dialog only takes the focus
      // of the window: the user is still typing.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(io.saved, isEmpty);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(io.saved.single.measuredKcal, 2600);
      expect(io.applied, isEmpty);
      // Nothing new: not saved again.
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(io.saved, hasLength(1));
      // Back in the app, typing goes on in the same field.
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.enterText(find.byKey(const Key('kcalField')), '2700');
      expect(io.saved, hasLength(1));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(io.saved.last.measuredKcal, 2700);
      expect(io.saved, hasLength(2));
    });

    testWidgets('background before loading or after closing: no error', (
      tester,
    ) async {
      final binding = tester.binding;
      addTearDown(
        () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
      );
      final io = FakeLimitsIo();
      await tester.pumpWidget(_host(LimitsScreen(deps: io.deps)));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('kcalField')), '2600');
      await tester.pumpWidget(const SizedBox());
      final count = io.saved.length;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(tester.takeException(), isNull);
      expect(io.saved, hasLength(count));
    });

    for (final (unit, lbs, kg, shown) in [
      ('lbs', true, 80.0, '176.4'),
      ('kg', false, 80.04, '80'),
    ]) {
      testWidgets('$unit: the weight back then stays exact until edited', (
        tester,
      ) async {
        useLbsNotifier.value = lbs;
        final io = FakeLimitsIo(
          inputs: EnergyInputs(
            source: EnergySource.myValue,
            measuredKcal: 2500,
            measuredWeightKg: kg,
          ),
        );
        await _pumpLimits(tester, io);
        final field = find.byKey(const Key('weightField'));
        expect(
          find.descendant(of: field, matching: find.text(shown)),
          findsOneWidget,
        );
        Future<void> submit(Key key, String text) async {
          await tester.enterText(find.byKey(key), text);
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
        }

        await tester.tap(find.byTooltip('Raise deficit'));
        expect(io.saved.last.measuredWeightKg, kg);
        await tester.tap(find.text('Estimate'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Medium'));
        expect(io.saved.last.measuredWeightKg, kg);
        await submit(const Key('ageField'), '40');
        expect(io.saved.last.measuredWeightKg, kg);
        await tester.tap(find.text('My value'));
        await tester.pumpAndSettle();
        await submit(const Key('kcalField'), '2600');
        expect(io.saved.last.measuredKcal, 2600);
        expect(io.saved.last.measuredWeightKg, kg);
        // A digit typed and taken back again is no change.
        await submit(const Key('weightField'), '17');
        await submit(const Key('weightField'), shown);
        expect(io.saved.last.measuredWeightKg, kg);

        await submit(const Key('weightField'), lbs ? '180' : '81');
        expect(
          io.saved.last.measuredWeightKg,
          closeTo(lbs ? 180 / 2.20462 : 81, 1e-9),
        );
        await submit(const Key('weightField'), shown);
        await tester.tap(find.byKey(const Key('useLimits')));
        await tester.pumpAndSettle();
        expect(io.saved.last.limitsBasisKg, 75);
        expect(io.saved.last.measuredWeightKg, kg);
      });
    }

    for (final kg in [29.0, 301.0]) {
      testWidgets('a stored weight of $kg kg shows the message, not a target', (
        tester,
      ) async {
        final io = FakeLimitsIo(
          inputs: EnergyInputs(
            source: EnergySource.myValue,
            measuredKcal: 9000,
            measuredWeightKg: kg,
          ),
        );
        await _pumpLimits(tester, io);
        expect(
          find.text('Enter your weight back then, from 30 to 300 kg.'),
          findsOneWidget,
        );
        expect(find.textContaining('Your daily target'), findsNothing);
        expect(_useButton(tester).onPressed, isNull);
      });
    }

    testWidgets('a huge target shows the 20 tallies that will be saved', (
      tester,
    ) async {
      final io = FakeLimitsIo(
        inputs: const EnergyInputs(measuredKcal: 99999, measuredWeightKg: 75),
      );
      await _pumpLimits(tester, io);
      expect(find.text('20 tallies'), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('toggle Estimate: age, formula and activity inputs', (
      tester,
    ) async {
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      expect(find.byKey(const Key('kcalField')), findsOneWidget);
      await tester.tap(find.text('Estimate'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('kcalField')), findsNothing);
      expect(find.byKey(const Key('ageField')), findsOneWidget);
      expect(find.text('Women'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);
      // No age yet → message, button disabled.
      expect(find.byKey(const Key('limitsError')), findsOneWidget);
      expect(_useButton(tester).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('ageField')), '40');
      await tester.tap(find.text('Men'));
      await tester.tap(find.text('Medium'));
      await tester.pumpAndSettle();
      final use = (11.472 * 75 + 873.1) * 1.85;
      expect(
        find.textContaining('Estimated use: ${use.round()} kcal'),
        findsOneWidget,
      );
      expect(find.text('${(use - 400).round()} kcal'), findsOneWidget);
      expect(_useButton(tester).onPressed, isNotNull);
    });

    testWidgets('invalid input disables the button and explains why', (
      tester,
    ) async {
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      await tester.enterText(find.byKey(const Key('kcalField')), '0');
      await tester.pumpAndSettle();
      expect(
        find.text('Enter your daily use, more than 0 kcal.'),
        findsOneWidget,
      );
      expect(_useButton(tester).onPressed, isNull);
      await tester.tap(find.byKey(const Key('useLimits')));
      await tester.pumpAndSettle();
      expect(io.applied, isEmpty);
      // The bad value is not stored; the last good one stays.
      expect(io.inputs.measuredKcal, 2500);
      await tester.enterText(find.byKey(const Key('weightField')), '25');
      await tester.enterText(find.byKey(const Key('kcalField')), '2500');
      await tester.pumpAndSettle();
      expect(
        find.text('Enter your weight back then, from 30 to 300 kg.'),
        findsOneWidget,
      );
    });

    testWidgets('input fields reject letters and limit length', (tester) async {
      await _pumpLimits(tester, FakeLimitsIo());
      await tester.enterText(find.byKey(const Key('kcalField')), '');
      await tester.enterText(find.byKey(const Key('kcalField')), '1a2-b3');
      await tester.pump();
      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('kcalField')),
          matching: find.byType(TextField),
        ),
      );
      expect(field.controller!.text, '123');
      // Max 5 digits: longer input is cut.
      await tester.enterText(find.byKey(const Key('kcalField')), '123456');
      await tester.pump();
      expect(field.controller!.text, '12345');
    });

    testWidgets('deficit stepper: +50, no cap at 600 or 25 % of use',
        (tester) async {
      await _pumpLimits(tester, FakeLimitsIo());
      expect(find.text('kcal a day'), findsOneWidget);
      expect(find.textContaining('up to'), findsNothing);
      for (var i = 0; i < 12; i++) {
        await tester.tap(find.byTooltip('Raise deficit'));
        await tester.pump();
      }
      expect(
        tester.widget<Text>(find.byKey(const Key('deficitValue'))).data,
        '1000',
      );
      expect(find.text('1425 kcal'), findsOneWidget);
      expect(find.byKey(const Key('lowTargetNote')), findsNothing);
    });

    testWidgets('very low target: muted note, limits can still be used', (
      tester,
    ) async {
      final io = FakeLimitsIo(
        inputs: const EnergyInputs(
          measuredKcal: 2500,
          measuredWeightKg: 80,
          deficitKcal: 1300,
        ),
      );
      await _pumpLimits(tester, io);
      final note = tester.widget<Text>(find.byKey(const Key('lowTargetNote')));
      expect(
        note.data,
        'This is a very low target. Many people need more.',
      );
      expect(note.style!.color, TortoColors.light.textMuted);
      await tester.tap(find.byKey(const Key('useLimits')));
      await tester.pumpAndSettle();
      expect(io.applied.single.targetKcal, 1125);
    });

    testWidgets('adjusted use of 0 or less: message, button disabled', (
      tester,
    ) async {
      final io = FakeLimitsIo();
      await _pumpLimits(tester, io);
      // 60 + 15 × (75 − 80) = −15 kcal.
      await tester.enterText(find.byKey(const Key('kcalField')), '60');
      await tester.pumpAndSettle();
      expect(find.textContaining('0 kcal or less'), findsOneWidget);
      expect(find.byKey(const Key('targetKcal')), findsNothing);
      expect(_useButton(tester).onPressed, isNull);
    });

    testWidgets('no weights yet: message instead of a suggestion', (
      tester,
    ) async {
      await _pumpLimits(tester, FakeLimitsIo(trend: null));
      expect(
        find.textContaining('Enter a weight on Today first'),
        findsOneWidget,
      );
      expect(_useButton(tester).onPressed, isNull);
    });

    testWidgets('5 kg away from the basis: hint, but nothing changes', (
      tester,
    ) async {
      final io = FakeLimitsIo(
        inputs: const EnergyInputs(
          measuredKcal: 2500,
          measuredWeightKg: 80,
          limitsBasisKg: 80,
        ),
      );
      await _pumpLimits(tester, io);
      expect(find.byKey(const Key('newLimitsHint')), findsOneWidget);
      expect(find.textContaining('moved 5.0 kg'), findsOneWidget);
      expect(io.applied, isEmpty);
    });

    testWidgets('less than 5 kg away: no hint', (tester) async {
      final io = FakeLimitsIo(
        inputs: const EnergyInputs(
          measuredKcal: 2500,
          measuredWeightKg: 80,
          limitsBasisKg: 79.9,
        ),
      );
      await _pumpLimits(tester, io);
      expect(find.byKey(const Key('newLimitsHint')), findsNothing);
    });
  });

  group('Settings', () {
    Future<void> pumpSettings(
      WidgetTester tester, {
      Future<void> Function()? delete,
    }) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _host(SettingsScreen(deleteAllData: delete ?? () async {})),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the mockup entries', (tester) async {
      await pumpSettings(tester);
      // Only on Today (owner decision, v0.7.2).
      expect(find.text('Suggested limits'), findsNothing);
      for (final t in [
        'Why it works this way',
        'Goal',
        'Appearance',
        'Units',
        'Decimal separator',
        'Export, share, import',
        'Delete all data',
        'About this app',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
    });

    testWidgets('the pages to read are the last section', (tester) async {
      await pumpSettings(tester);
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      final order = [
        'App',
        'Your data',
        'Delete all data',
        'Help and info',
        'Why it works this way',
        'About this app',
      ].map(top).toList();
      expect(order, [...order]..sort());
    });

    testWidgets('delete dialog names everything that is deleted', (
      tester,
    ) async {
      var deleted = 0;
      await pumpSettings(tester, delete: () async => deleted++);
      await tester.tap(find.text('Delete all data'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('weights, tallies, categories and energy inputs'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(deleted, 0);
      await tester.tap(find.text('Delete all data'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete all'));
      await tester.pumpAndSettle();
      expect(deleted, 1);
    });

    testWidgets('Why page opens inside the tab and "Back" returns', (
      tester,
    ) async {
      await pumpSettings(tester);
      await tester.tap(find.text('Why it works this way'));
      await tester.pumpAndSettle();
      expect(find.byType(WhyScreen), findsOneWidget);
      await tester.tap(find.text('Back to settings'));
      await tester.pumpAndSettle();
      expect(find.byType(WhyScreen), findsNothing);
      expect(find.text('Goal'), findsOneWidget);
    });

    testWidgets('choice dialog changes the decimal separator', (tester) async {
      await pumpSettings(tester);
      await tester.tap(find.text('Decimal separator'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comma (90,00 kg)'));
      await tester.pumpAndSettle();
      expect(decimalSeparatorNotifier.value, DecimalSeparator.comma);
      expect(find.text('Comma'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('decimalSeparator'), 'comma');
    });

    testWidgets('export page offers weight and tally CSV', (tester) async {
      await pumpSettings(tester);
      await tester.tap(find.text('Export, share, import'));
      await tester.pumpAndSettle();
      for (final t in [
        'Export as CSV',
        'Share CSV',
        'Import from CSV',
        'Export tallies as CSV',
        'Share tallies CSV',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
    });

    testWidgets('choice dialog changes the goal', (tester) async {
      await pumpSettings(tester);
      await tester.tap(find.text('Goal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maintain'));
      await tester.pumpAndSettle();
      expect(goalNotifier.value, WeightGoal.maintain);
    });
  });

  group('tally CSV file', () {
    test('null without tallies', () {
      expect(tallyCsvFile([], DateTime(2026, 3, 10)), isNull);
    });
    test('bytes are the tally CSV, file name carries the date', () {
      const rows = [
        TallyCsvRow(
          date: '2026-03-09',
          category: '=SUM(A1)',
          unit: '1 tbsp',
          limit: 3,
          count: 2,
          kind: TallyKind.limit,
        ),
      ];
      final f = tallyCsvFile(rows, DateTime(2026, 3, 10, 23, 59))!;
      expect(f.fileName, 'tortotrack-tallies-2026-03-10.csv');
      expect(utf8.decode(f.bytes), buildTallyCsv(rows));
      expect(utf8.decode(f.bytes), contains("'=SUM(A1)"));
    });
  });

  test('links always open in the external browser', () async {
    expect(linkLaunchMode, LaunchMode.externalApplication);
    final modes = <LaunchMode>[];
    final ok = await launchInBrowser(
      Uri.parse('https://example.org'),
      launch: (uri, {LaunchMode mode = LaunchMode.platformDefault}) async {
        modes.add(mode);
        return true;
      },
    );
    expect(ok, isTrue);
    expect(modes, [LaunchMode.externalApplication]);
  });

  group('About and links', () {
    late List<Uri> opened;
    setUp(() {
      opened = [];
      linkLauncher = (uri) async {
        opened.add(uri);
        return true;
      };
    });

    testWidgets('About shows authorship, version, licence, privacy', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(const AboutScreen()));
      expect(find.text(appVersion), findsOneWidget);
      expect(find.textContaining('written by Claude'), findsOneWidget);
      expect(find.textContaining('c4ssiopeia'), findsWidgets);
      expect(find.text('PolyForm Noncommercial 1.0.0'), findsOneWidget);
      expect(find.text(privacyText), findsOneWidget);
      // One privacy promise, one wording (design round 3): no second
      // "this device" variant anywhere on the page.
      expect(privacyText, 'Your data never leaves your phone.');
      expect(find.textContaining('this device'), findsNothing);
      expect(find.textContaining('never leaves'), findsOneWidget);
      await tester.tap(find.text('c4ssiopeia/tortotrack'));
      await tester.pump();
      expect(opened, [Uri.parse('https://github.com/c4ssiopeia/tortotrack')]);
      await tester.tap(find.text('Licences'));
      await tester.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
    });

    testWidgets('Why page: texts, health notice, links open in browser', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(const WhyScreen()));
      expect(find.text('Why a trend line'), findsOneWidget);
      expect(find.text('Where the limits come from'), findsOneWidget);
      expect(find.text(healthNotice), findsOneWidget);
      await tester.tap(find.text("The Hacker's Diet"));
      await tester.pump();
      expect(opened.single.toString(), 'https://www.fourmilab.ch/hackdiet/');
      expect(whyPageUrls, hasLength(10));
      expect(whyPageUrls.every((u) => Uri.parse(u).scheme == 'https'), isTrue);
    });

    testWidgets('openExternalLink refuses non-https and reports failure', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (ctx) => TextButton(
              onPressed: () async {
                await openExternalLink(ctx, 'http://example.org');
                if (ctx.mounted) await openExternalLink(ctx, 'intent://x');
              },
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      expect(find.text('Could not open the link.'), findsWidgets);
    });

    testWidgets('openExternalLink: launcher failure shows a snackbar', (
      tester,
    ) async {
      linkLauncher = (_) async => false;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (ctx) => TextButton(
              onPressed: () => openExternalLink(ctx, 'https://example.org'),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text('Could not open the link.'), findsOneWidget);
    });
  });
}

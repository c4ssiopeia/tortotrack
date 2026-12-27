// Unit tests for the pure logic behind the Suggested limits page
// (lib/pages/limits_screen.dart: LimitsForm, parseUserNumber, latestTrendKg).
import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/pages/limits_screen.dart';
import 'package:tortotrack/src/energy_prefs.dart';
import 'package:tortotrack/src/limits.dart';

void main() {
  // Lastenheft acceptance example: 2500 kcal measured at 80 kg, trend 75 kg,
  // deficit 400 → target 2025 kcal, limits 3 / 1 / 1.
  const acceptance = LimitsForm(
    trendKg: 75,
    kcalText: '2500',
    weightText: '80',
  );

  group('parseUserNumber', () {
    test('accepts dot and comma', () {
      expect(parseUserNumber('80.5'), 80.5);
      expect(parseUserNumber('80,5'), 80.5);
      expect(parseUserNumber(' 2500 '), 2500);
    });
    test('rejects empty, signs, letters, several separators, too long', () {
      for (final t in [
        '',
        '-5',
        '+5',
        '1e3',
        '9..2',
        '9.2.1',
        'abc',
        '123456789',
      ]) {
        expect(parseUserNumber(t), isNull, reason: t);
      }
    });
  });

  group('My value', () {
    test('acceptance example: 2025 kcal, 3/1/1', () {
      expect(acceptance.error, isNull);
      expect(acceptance.useKcal, 2425);
      final s = acceptance.suggestion!;
      expect(s.targetKcal, 2025);
      expect([s.oilTallies, s.nutsTallies, s.snackTallies], [3, 1, 1]);
    });

    test('daily use: any number above 0 (no range since v0.7)', () {
      const same = LimitsForm(trendKg: 80, kcalText: '1', weightText: '80');
      for (final t in ['1', '900', '1199', '6001', '12000', '99999']) {
        final f = same.copyWith(kcalText: t);
        expect(f.error, isNull, reason: t);
        expect(f.useKcal, double.parse(t), reason: t);
      }
      for (final t in ['', '0', '00000', '-5', 'NaN', 'Infinity', '1e9']) {
        final f = same.copyWith(kcalText: t);
        expect(f.error, 'Enter your daily use, more than 0 kcal.', reason: t);
        expect(f.suggestion, isNull, reason: t);
      }
    });

    test('weight back then must be within 30..300 kg', () {
      expect(
        acceptance.copyWith(weightText: '29.9').error,
        contains('weight back then'),
      );
      expect(acceptance.copyWith(weightText: '300.1').error, isNotNull);
      expect(acceptance.copyWith(weightText: '30').error, isNull);
    });

    test('weight in lbs is converted to kg', () {
      const f = LimitsForm(
        trendKg: 75,
        kcalText: '2500',
        weightText: '176.4',
        useLbs: true,
      );
      expect(f.measuredWeightKg, closeTo(80.0, 0.02));
      expect(f.suggestion!.targetKcal, 2025);
    });
  });

  group('Estimate', () {
    const est = LimitsForm(
      trendKg: 80,
      source: EnergySource.estimate,
      ageText: '40',
      sex: Sex.male,
      activity: Activity.medium,
    );

    test('uses BMR × activity at the trend weight', () {
      expect(est.useKcal, closeTo((11.472 * 80 + 873.1) * 1.85, 1e-9));
    });

    test('age 18..100 only, whole years', () {
      expect(est.copyWith(ageText: '17').error, contains('age'));
      expect(est.copyWith(ageText: '101').error, isNotNull);
      expect(est.copyWith(ageText: '4.5').error, isNotNull);
      expect(est.copyWith(ageText: '18').error, isNull);
    });

    test('ignores invalid My value fields', () {
      expect(est.copyWith(kcalText: 'x').error, isNull);
    });
  });

  group('trend-adjusted My value must stay above 0', () {
    test('0 or less gives a message instead of a result', () {
      // 15 × (80 − 120) = −600 kcal for the weight lost since.
      for (final kcal in ['600', '599', '1']) {
        final f = LimitsForm(trendKg: 80, kcalText: kcal, weightText: '120');
        expect(f.error, contains('0 kcal or less'), reason: kcal);
        expect(f.suggestion, isNull, reason: kcal);
        expect(f.useKcal, isNull, reason: kcal);
      }
    });
    test('small and large results are fine', () {
      const low = LimitsForm(trendKg: 80, kcalText: '1200', weightText: '120');
      expect(low.error, isNull);
      expect(low.useKcal, 600);
      const high = LimitsForm(trendKg: 75, kcalText: '6000', weightText: '30');
      expect(high.useKcal, 6675);
    });
  });

  test('no trend yet → message, no suggestion', () {
    const f = LimitsForm(trendKg: null, kcalText: '2500', weightText: '80');
    expect(f.error, contains('weight on Today'));
    expect(f.suggestion, isNull);
  });

  group('deficit stepper', () {
    test('steps by 50 from 0 up to the energy use', () {
      var f = acceptance; // use 2425
      f = f.raiseDeficit();
      expect(f.effectiveDeficit, 450);
      for (var i = 0; i < 10; i++) {
        f = f.raiseDeficit();
      }
      expect(f.effectiveDeficit, 950, reason: 'no stop at 600 any more');
      for (var i = 0; i < 40; i++) {
        f = f.raiseDeficit();
      }
      expect(f.effectiveDeficit, 2425);
      expect(f.canRaiseDeficit, isFalse);
      expect(f.suggestion!.targetKcal, 0);
      for (var i = 0; i < 60; i++) {
        f = f.lowerDeficit();
      }
      expect(f.effectiveDeficit, 0);
      expect(f.canLowerDeficit, isFalse);
      expect(f.suggestion!.targetKcal, 2425);
    });

    test('a saved deficit is not rewritten by a smaller energy use', () {
      final f = acceptance.copyWith(deficitKcal: 900, kcalText: '300');
      expect(f.effectiveDeficit, 225);
      final saved = f.toInputs(previous: const EnergyInputs(), basisKg: null);
      expect(saved.deficitKcal, 900);
    });

    test('the stepper changes the requested deficit, not the clamped one', () {
      // Use 25 kcal: "25" on the way to "2500", so 400 is shown as 25.
      final typing = acceptance.copyWith(kcalText: '25', weightText: '75');
      expect(typing.effectiveDeficit, 25);
      expect(typing.canRaiseDeficit, isFalse);
      final done = typing.lowerDeficit().copyWith(kcalText: '2500');
      expect(done.effectiveDeficit, 350);
      // Raising past an intermediate use is not cut to it either.
      final raised = typing.copyWith(kcalText: '420').raiseDeficit();
      expect(raised.effectiveDeficit, 420);
      expect(raised.copyWith(kcalText: '2500').effectiveDeficit, 450);
    });

    test('Maintain: target is the use itself', () {
      final f = acceptance.copyWith(goal: WeightGoal.maintain);
      expect(f.suggestion!.targetKcal, 2425);
    });
  });

  group('surplus stepper (Gain)', () {
    final gain = acceptance.copyWith(goal: WeightGoal.gain); // use 2425
    test('steps by 50, never below 0, separate from the deficit', () {
      expect(gain.suggestion!.targetKcal, 2725);
      expect(gain.suggestion!.oilAndNutsAreGoals, isTrue);
      var f = gain.raiseSurplus();
      expect((f.surplusKcal, f.deficitKcal), (350, defaultDeficitKcal));
      expect(f.suggestion!.targetKcal, 2775);
      f = f.copyWith(surplusKcal: 30).lowerSurplus();
      expect(f.surplusKcal, 0);
      expect(f.canLowerSurplus, isFalse);
      expect(f.lowerSurplus().surplusKcal, 0);
      expect(f.suggestion!.targetKcal, 2425);
    });
    test('may be larger than the energy use', () {
      var f = gain.copyWith(surplusKcal: 5000);
      expect(f.suggestion!.targetKcal, 7425);
      f = f.copyWith(surplusKcal: maxSurplusKcal);
      expect(f.canRaiseSurplus, isFalse);
    });
    test('Lose and Maintain ignore it', () {
      final f = gain.copyWith(surplusKcal: 5000);
      expect(f.copyWith(goal: WeightGoal.lose).suggestion!.targetKcal, 2025);
      expect(
        f.copyWith(goal: WeightGoal.maintain).suggestion!.targetKcal,
        2425,
      );
    });
  });

  group('low target note', () {
    test('My value: below 1200 kcal', () {
      expect(acceptance.showLowTargetNote, isFalse); // 2025
      expect(acceptance.copyWith(deficitKcal: 1225).showLowTargetNote, isFalse);
      expect(acceptance.copyWith(deficitKcal: 1226).showLowTargetNote, isTrue);
      // Never blocks: there is still a suggestion.
      expect(acceptance.copyWith(deficitKcal: 2000).suggestion, isNotNull);
    });
    test('Estimate: below the own BMR, also above 1200 kcal', () {
      // BMR 11.472 × 80 + 873.1 = 1790.86; use × 1.55 = 2775.83.
      const est = LimitsForm(
        trendKg: 80,
        source: EnergySource.estimate,
        ageText: '40',
        sex: Sex.male,
      );
      expect(est.copyWith(deficitKcal: 950).showLowTargetNote, isFalse); // 1826
      expect(est.copyWith(deficitKcal: 1000).showLowTargetNote, isTrue); // 1776
    });
    test('no note while there is no result', () {
      expect(acceptance.copyWith(kcalText: '').showLowTargetNote, isFalse);
    });
  });

  group('toInputs', () {
    test('keeps previous valid values when a field is empty', () {
      const prev = EnergyInputs(measuredKcal: 2500, measuredWeightKg: 80);
      final e = acceptance
          .copyWith(kcalText: '')
          .toInputs(previous: prev, basisKg: 90);
      expect(e.measuredKcal, 2500);
      expect(e.limitsBasisKg, 90);
      expect(e.source, EnergySource.myValue);
    });

    test('fromInputs round-trips saved values', () {
      final f = LimitsForm.fromInputs(
        const EnergyInputs(
          source: EnergySource.estimate,
          measuredKcal: 2500,
          measuredWeightKg: 80,
          age: 40,
          sex: Sex.male,
          activity: Activity.high,
          deficitKcal: 350,
          surplusKcal: 150,
        ),
        trendKg: 75,
        goal: WeightGoal.gain,
        useLbs: false,
      );
      expect([f.kcalText, f.weightText, f.ageText], ['2500', '80', '40']);
      expect(
        [f.source, f.sex, f.activity],
        [EnergySource.estimate, Sex.male, Activity.high],
      );
      expect((f.deficitKcal, f.surplusKcal), (350, 150));
      final back = f.toInputs(previous: const EnergyInputs(), basisKg: null);
      expect((back.deficitKcal, back.surplusKcal), (350, 150));
    });

    test('the stored weight is used exactly, in kg and lbs alike', () {
      for (final kg in [30.0, 80.0, 300.0]) {
        for (final lbs in [false, true]) {
          final f = LimitsForm.fromInputs(
            EnergyInputs(measuredKcal: 9000, measuredWeightKg: kg),
            trendKg: 75,
            goal: WeightGoal.lose,
            useLbs: lbs,
          );
          expect(f.measuredWeightKg, kg, reason: '$kg, lbs: $lbs');
          expect(f.useKcal, 9000 - 15 * (kg - 75), reason: '$kg, lbs: $lbs');
          // Other changes keep it, an emptied field does not.
          expect(f.raiseDeficit().measuredWeightKg, kg);
          expect(f.copyWith(weightText: '').measuredWeightKg, isNull);
        }
      }
    });

    test('a small edit of the stored weight counts', () {
      for (final (lbs, shown, typed, kg) in [
        (false, '80', '80.1', 80.1),
        (true, '176.4', '176.5', 176.5 / 2.20462),
      ]) {
        final f = LimitsForm.fromInputs(
          const EnergyInputs(measuredKcal: 2500, measuredWeightKg: 80),
          trendKg: 75,
          goal: WeightGoal.lose,
          useLbs: lbs,
        );
        expect(f.weightText, shown);
        final edited = f.copyWith(weightText: typed);
        expect(edited.measuredWeightKg, closeTo(kg, 1e-9), reason: typed);
        expect(edited.useKcal, closeTo(2500 - 15 * (kg - 75), 1e-9));
        final saved = edited.toInputs(
          previous: const EnergyInputs(measuredWeightKg: 80),
          basisKg: null,
        );
        expect(saved.measuredWeightKg, closeTo(kg, 1e-9), reason: typed);
      }
    });

    test('a stored weight outside 30..300 kg is reported, not used', () {
      for (final kg in [29.0, 301.0]) {
        for (final lbs in [false, true]) {
          final f = LimitsForm.fromInputs(
            EnergyInputs(measuredKcal: 9000, measuredWeightKg: kg),
            trendKg: 75,
            goal: WeightGoal.lose,
            useLbs: lbs,
          );
          final reason = '$kg, lbs: $lbs';
          expect(f.weightText, isNotEmpty, reason: reason);
          expect(f.measuredWeightKg, isNull, reason: reason);
          expect(f.error, contains('weight back then'), reason: reason);
          expect(f.suggestion, isNull, reason: reason);
        }
      }
    });

    test('surplus: default 300, a negative stored value reads as 0', () {
      LimitsForm from(int? kcal) => LimitsForm.fromInputs(
        EnergyInputs(surplusKcal: kcal),
        trendKg: 75,
        goal: WeightGoal.gain,
        useLbs: false,
      );
      expect(from(null).surplusKcal, 300);
      expect(from(-100).surplusKcal, 0);
    });
  });

  test('latestTrendKg: newest trend value, null without entries', () {
    expect(latestTrendKg([]), isNull);
    final entries = [
      const WeightEntry(date: '2026-03-01', weightKg: 90),
      const WeightEntry(date: '2026-03-02', weightKg: 80),
    ];
    final expected = calculateTrend({'2026-03-01': 90, '2026-03-02': 80});
    expect(latestTrendKg(entries), expected['2026-03-02']);
  });

  group('shouldOfferNewLimits', () {
    LimitsDeps deps(double? trend, double? basis) => LimitsDeps(
      loadTrendKg: () async => trend,
      loadInputs: () async => EnergyInputs(limitsBasisKg: basis),
    );
    test('true from 5 kg away, false below or without data', () async {
      expect(await shouldOfferNewLimits(deps: deps(75, 80)), isTrue);
      expect(await shouldOfferNewLimits(deps: deps(85, 80)), isTrue);
      expect(await shouldOfferNewLimits(deps: deps(76, 80)), isFalse);
      expect(await shouldOfferNewLimits(deps: deps(75, null)), isFalse);
      expect(await shouldOfferNewLimits(deps: deps(null, 80)), isFalse);
    });
  });
}

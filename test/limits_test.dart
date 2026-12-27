import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/src/limits.dart';

void main() {
  group('acceptance example (Lastenheft "Abnahme")', () {
    test('2500 kcal at 80 kg, trend 75 kg, deficit 400 → 2025 kcal, 3/1/1', () {
      final use = myValueKcal(
          measuredKcal: 2500, weightAtMeasurementKg: 80, trendKg: 75);
      expect(use, closeTo(2425, 1e-9)); // 2500 + 15 × (75 − 80)
      final s = suggestLimits(useKcal: use, goal: WeightGoal.lose, deficitKcal: 400);
      expect(s.targetKcal, 2025);
      expect(s.oilGrams, closeTo(40 * 2025 / 2400, 1e-9)); // 33.75 g
      expect(s.nutsGrams, closeTo(50 * 2025 / 2400, 1e-9)); // 42.2 g
      expect(s.snackKcal, closeTo(202.5, 1e-9));
      expect([s.oilTallies, s.nutsTallies, s.snackTallies], [3, 1, 1]);
    });
  });

  group('myValueKcal', () {
    test('weight gain since measurement raises use by 15 kcal/kg', () {
      expect(
          myValueKcal(
              measuredKcal: 2000, weightAtMeasurementKg: 80, trendKg: 82),
          closeTo(2030, 1e-9));
    });
  });

  group('basalMetabolicRate', () {
    // Expected values computed by hand from the Lastenheft tables at 70 kg.
    final cases = <(Sex, int, double)>[
      (Sex.female, 18, 14.818 * 70 + 486.6),
      (Sex.female, 29, 14.818 * 70 + 486.6),
      (Sex.female, 30, 8.126 * 70 + 845.6),
      (Sex.female, 59, 8.126 * 70 + 845.6),
      (Sex.female, 60, 9.082 * 70 + 658.5),
      (Sex.female, 90, 9.082 * 70 + 658.5),
      (Sex.male, 18, 15.057 * 70 + 692.2),
      (Sex.male, 29, 15.057 * 70 + 692.2),
      (Sex.male, 30, 11.472 * 70 + 873.1),
      (Sex.male, 59, 11.472 * 70 + 873.1),
      (Sex.male, 60, 11.711 * 70 + 587.7),
    ];
    for (final (sex, age, expected) in cases) {
      test('${sex.name} age $age', () {
        expect(basalMetabolicRate(sex: sex, age: age, weightKg: 70),
            closeTo(expected, 1e-9));
      });
    }

    test('rejects age below 18', () {
      expect(() => basalMetabolicRate(sex: Sex.male, age: 17, weightKg: 70),
          throwsArgumentError);
    });
  });

  group('estimatedUseKcal', () {
    test('activity factors 1.55 / 1.85 / 2.2', () {
      final bmr = 8.126 * 80 + 845.6;
      expect(
          estimatedUseKcal(
              sex: Sex.female, age: 40, weightKg: 80, activity: Activity.low),
          closeTo(bmr * 1.55, 1e-9));
      expect(
          estimatedUseKcal(
              sex: Sex.female,
              age: 40,
              weightKg: 80,
              activity: Activity.medium),
          closeTo(bmr * 1.85, 1e-9));
      expect(
          estimatedUseKcal(
              sex: Sex.female, age: 40, weightKg: 80, activity: Activity.high),
          closeTo(bmr * 2.2, 1e-9));
    });
  });

  group('deficit clamping', () {
    test('default is 400', () {
      expect(targetKcal(useKcal: 2500, goal: WeightGoal.lose), 2100);
    });
    test('no cap below the energy use (v0.7)', () {
      expect(clampDeficit(900, 3000), 900);
      expect(clampDeficit(600, 2000), 600);
      expect(targetKcal(useKcal: 2000, goal: WeightGoal.lose, deficitKcal: 1500), 500);
      expect(clampDeficit(20, 2000), 20);
      expect(clampDeficit(0, 2000), 0);
    });
    test('never negative: neither the deficit nor the target', () {
      expect(clampDeficit(-50, 2000), 0);
      expect(clampDeficit(2001, 2000), 2000);
      expect(targetKcal(useKcal: 300, goal: WeightGoal.lose, deficitKcal: 400), 0);
      expect(targetKcal(useKcal: 300.7, goal: WeightGoal.lose, deficitKcal: 400),
          greaterThanOrEqualTo(0));
      expect(targetKcal(useKcal: 2000, goal: WeightGoal.lose, deficitKcal: -50), 2000);
    });
    test('unusable energy use allows no deficit instead of crashing', () {
      for (final use in [0.0, -5.0, double.nan, double.infinity]) {
        expect(maxDeficitFor(use), 0, reason: '$use');
        expect(clampDeficit(400, use), 0, reason: '$use');
      }
    });
    test('deficit only applies when losing', () {
      expect(
          targetKcal(
              useKcal: 2200, goal: WeightGoal.maintain, deficitKcal: 500),
          2200);
      expect(
          targetKcal(useKcal: 2200, goal: WeightGoal.gain, deficitKcal: 500),
          2500);
    });
  });

  group('surplus (Gain)', () {
    int gain(double use, int surplus) => targetKcal(
        useKcal: use, goal: WeightGoal.gain, surplusKcal: surplus);
    test('default is 300, added to the use', () {
      expect(targetKcal(useKcal: 2500, goal: WeightGoal.gain), 2800);
      expect(gain(2500, 450), 2950);
      expect(gain(2500.6, 0), 2501);
    });
    test('never negative, no cap besides the technical guard', () {
      expect(gain(2500, -50), 2500);
      expect(gain(2500, 9000), 11500);
      expect(clampSurplus(1 << 40), maxSurplusKcal);
    });
    test('only applies when gaining', () {
      for (final g in [WeightGoal.lose, WeightGoal.maintain]) {
        expect(
            targetKcal(
                useKcal: 2000, goal: g, deficitKcal: 0, surplusKcal: 500),
            2000);
      }
    });
    test('oil and nuts become goals for Gain only', () {
      SuggestedLimits s(WeightGoal g) => suggestLimits(useKcal: 2425, goal: g);
      expect(s(WeightGoal.gain).oilAndNutsAreGoals, isTrue);
      expect(s(WeightGoal.gain).targetKcal, 2725);
      expect(s(WeightGoal.lose).oilAndNutsAreGoals, isFalse);
      expect(s(WeightGoal.maintain).oilAndNutsAreGoals, isFalse);
    });
  });

  group('isLowTarget', () {
    test('without a known BMR: below 1200 kcal', () {
      expect(isLowTarget(1199), isTrue);
      expect(isLowTarget(1200), isFalse);
    });
    test('with a known BMR: below the BMR', () {
      expect(isLowTarget(1500, bmrKcal: 1500.5), isTrue);
      expect(isLowTarget(1501, bmrKcal: 1500.5), isFalse);
      expect(isLowTarget(1100, bmrKcal: 1050), isFalse);
    });
  });

  group('tallies', () {
    test('rounds down', () {
      expect(tallies(39.9, 10), 3);
      expect(tallies(49.9, 25), 1);
      expect(tallies(299, 150), 1);
      expect(tallies(300, 150), 2);
    });
    test('minimum 1 for a very low target', () {
      final zero = SuggestedLimits.forTarget(0);
      expect([zero.oilTallies, zero.nutsTallies, zero.snackTallies], [1, 1, 1]);
      final s = SuggestedLimits.forTarget(500);
      expect([s.oilTallies, s.nutsTallies, s.snackTallies], [1, 1, 1]);
    });
    test('higher target scales up', () {
      final s = SuggestedLimits.forTarget(3000); // 50 g, 62.5 g, 300 kcal
      expect([s.oilTallies, s.nutsTallies, s.snackTallies], [5, 2, 2]);
    });
    test('never above the 20 a category can store', () {
      expect(tallies(200, 10), 20);
      expect(tallies(210, 10), 20);
      final s = SuggestedLimits.forTarget(100000);
      expect([s.oilTallies, s.nutsTallies, s.snackTallies], [20, 20, 20]);
    });
  });

  group('needsNewLimits', () {
    test('no limits applied yet → false', () {
      expect(needsNewLimits(trendKg: 80, basisKg: null), isFalse);
    });
    test('4.9 kg off → false, 5 kg off (either way) → true', () {
      expect(needsNewLimits(trendKg: 75.1, basisKg: 80), isFalse);
      expect(needsNewLimits(trendKg: 75, basisKg: 80), isTrue);
      expect(needsNewLimits(trendKg: 85, basisKg: 80), isTrue);
    });
  });

  group('isPlateau', () {
    Map<String, double> series(int days, double Function(int) f) {
      final start = DateTime.utc(2026, 1, 1);
      return {
        for (var i = 0; i < days; i++)
          start
              .add(Duration(days: i))
              .toIso8601String()
              .substring(0, 10): f(i),
      };
    }

    test('flat trend over 3 weeks → plateau', () {
      expect(isPlateau(series(22, (i) => 80 - i * 0.005)), isTrue);
    });
    test('falling trend → no plateau', () {
      expect(isPlateau(series(22, (i) => 80 - i * 0.05)), isFalse);
    });
    test('change of 0.21 kg → no plateau', () {
      expect(isPlateau(series(22, (i) => 80 - i * 0.21 / 21)), isFalse);
    });
    test('less than 3 weeks of data → false', () {
      expect(isPlateau(series(20, (_) => 80)), isFalse);
      expect(isPlateau({}), isFalse);
    });
  });
}

import 'tally_presets.dart' show TallyRules;

// Pure calculation for "Suggested limits" — no Flutter, no I/O, so every
// formula is unit-tested. Source: docs/v0.6/Lastenheft.md, section
// "Berechnung" (the Lastenheft wins over the mockup, e.g. no rounding of the
// target to 10 kcal).

/// Lose, maintain or gain weight. Chosen in Settings and nowhere else.
enum WeightGoal { lose, maintain, gain }

enum Sex { female, male }

/// Activity level → physical activity factor (PAL) for the estimate.
enum Activity {
  low(1.55),
  medium(1.85),
  high(2.2);

  const Activity(this.factor);
  final double factor;
}

/// Youngest age the BMR tables are valid for.
const int minEstimateAge = 18;

/// Default deficit ("Eat less by") in kcal. There is no upper cap besides the
/// energy use itself (owner decision, v0.7): the app informs, it does not
/// restrict; only negative values are refused.
const int defaultDeficitKcal = 400;

/// Default surplus ("Eat more by") in kcal for people who want to gain.
const int defaultSurplusKcal = 300;

/// Technical guard only: keeps the number at five digits, like the daily use
/// field, so nothing overflows. Far above any real surplus.
const int maxSurplusKcal = 99950;

/// Below this target the page shows a neutral note if the person's own basal
/// metabolic rate is not known (see [isLowTarget]).
const int lowTargetKcal = 1200;

/// Trend change (kg) from the weight the limits were based on that triggers
/// the offer of new limits.
const double newLimitsThresholdKg = 5.0;

/// Plateau: trend change below this over [plateauDays] days.
const double plateauThresholdKg = 0.2;
const int plateauDays = 21;

/// Reference energy intake the gram amounts are scaled from.
const double _referenceKcal = 2400;

/// Size of one tally.
const double oilGramsPerTally = 10;
const double nutsGramsPerTally = 25;
const double snackKcalPerTally = 150;

/// "My value": a measured energy use adjusted to the current trend.
/// Each kg of body weight is worth ~15 kcal of daily energy use.
double myValueKcal({
  required double measuredKcal,
  required double weightAtMeasurementKg,
  required double trendKg,
}) =>
    measuredKcal + 15 * (trendKg - weightAtMeasurementKg);

/// Basal metabolic rate (kcal/day) from the age-banded tables
/// (bands 18–29, 30–59, 60+). Throws [ArgumentError] below [minEstimateAge].
double basalMetabolicRate({
  required Sex sex,
  required int age,
  required double weightKg,
}) {
  if (age < minEstimateAge) {
    throw ArgumentError.value(age, 'age', 'must be at least $minEstimateAge');
  }
  final (a, b) = switch ((sex, age)) {
    (Sex.female, < 30) => (14.818, 486.6),
    (Sex.female, < 60) => (8.126, 845.6),
    (Sex.female, _) => (9.082, 658.5),
    (Sex.male, < 30) => (15.057, 692.2),
    (Sex.male, < 60) => (11.472, 873.1),
    (Sex.male, _) => (11.711, 587.7),
  };
  return a * weightKg + b;
}

/// "Estimate": BMR × activity factor.
double estimatedUseKcal({
  required Sex sex,
  required int age,
  required double weightKg,
  required Activity activity,
}) =>
    basalMetabolicRate(sex: sex, age: age, weightKg: weightKg) *
    activity.factor;

/// Largest possible deficit: the whole energy use, so that the target never
/// becomes negative. 0 for an unusable use (not finite or not above 0).
int maxDeficitFor(double useKcal) =>
    useKcal.isFinite && useKcal > 0 ? useKcal.floor() : 0;

/// Keeps a requested deficit between 0 and [maxDeficitFor].
int clampDeficit(int requested, double useKcal) =>
    requested.clamp(0, maxDeficitFor(useKcal));

/// Keeps a requested surplus between 0 and [maxSurplusKcal].
int clampSurplus(int requested) => requested.clamp(0, maxSurplusKcal);

/// Whether [targetKcal] deserves the "very low target" note: below the
/// person's basal metabolic rate if known, otherwise below [lowTargetKcal].
/// Information only; it must never block anything.
bool isLowTarget(int targetKcal, {double? bmrKcal}) =>
    targetKcal < (bmrKcal ?? lowTargetKcal);

/// Target intake: use − deficit when losing, use + surplus when gaining,
/// otherwise the use itself.
int targetKcal({
  required double useKcal,
  required WeightGoal goal,
  int deficitKcal = defaultDeficitKcal,
  int surplusKcal = defaultSurplusKcal,
}) =>
    switch (goal) {
      WeightGoal.lose => useKcal - clampDeficit(deficitKcal, useKcal),
      WeightGoal.maintain => useKcal,
      WeightGoal.gain => useKcal + clampSurplus(surplusKcal),
    }
        .round();

/// Rounds down to whole tallies, but never below 1 and never above what a
/// category can store, so the page shows exactly what will be saved.
int tallies(double amount, double perTally) =>
    (amount / perTally).floor().clamp(1, TallyRules.maxLimit);

/// Suggested limits for the three fixed categories.
class SuggestedLimits {
  final int targetKcal;
  final double oilGrams;
  final double nutsGrams;
  final double snackKcal;

  /// Oil and nuts are goals (at least) for people who want to gain; sweets
  /// are always a limit.
  final bool oilAndNutsAreGoals;

  const SuggestedLimits._(this.targetKcal, this.oilGrams, this.nutsGrams,
      this.snackKcal, this.oilAndNutsAreGoals);

  /// Oil = 40 g × target / 2400, nuts = 50 g × target / 2400,
  /// snacks = 10 % of target.
  factory SuggestedLimits.forTarget(int targetKcal,
          {WeightGoal goal = WeightGoal.lose}) =>
      SuggestedLimits._(
        targetKcal,
        40 * targetKcal / _referenceKcal,
        50 * targetKcal / _referenceKcal,
        0.10 * targetKcal,
        goal == WeightGoal.gain,
      );

  int get oilTallies => tallies(oilGrams, oilGramsPerTally);
  int get nutsTallies => tallies(nutsGrams, nutsGramsPerTally);
  int get snackTallies => tallies(snackKcal, snackKcalPerTally);
}

/// Convenience: energy use → target → suggested limits.
SuggestedLimits suggestLimits({
  required double useKcal,
  required WeightGoal goal,
  int deficitKcal = defaultDeficitKcal,
  int surplusKcal = defaultSurplusKcal,
}) =>
    SuggestedLimits.forTarget(
        targetKcal(
            useKcal: useKcal,
            goal: goal,
            deficitKcal: deficitKcal,
            surplusKcal: surplusKcal),
        goal: goal);

/// True when the trend moved [newLimitsThresholdKg] or more away from the
/// weight the current limits were based on. The app then OFFERS new limits —
/// it never changes them silently. `null` basis (no limits applied yet) → false.
bool needsNewLimits({required double trendKg, required double? basisKg}) {
  if (basisKg == null) return false;
  return (trendKg - basisKg).abs() >= newLimitsThresholdKg - 1e-9;
}

/// Plateau detection on a trend map ('YYYY-MM-DD' → kg, as produced by
/// `calculateTrend`). Compares the newest trend value with the value
/// [plateauDays] days earlier (or the closest earlier day, at most 7 days
/// further back). Returns false when there is not enough history.
bool isPlateau(Map<String, double> trendByDate) {
  if (trendByDate.isEmpty) return false;
  final dates = trendByDate.keys.toList()..sort();
  final last = _utc(dates.last);
  final reference = last.subtract(const Duration(days: plateauDays));
  final oldest = reference.subtract(const Duration(days: 7));

  String? refKey;
  for (final d in dates.reversed) {
    final dt = _utc(d);
    if (dt.isAfter(reference)) continue;
    if (dt.isBefore(oldest)) break;
    refKey = d;
    break;
  }
  if (refKey == null) return false;
  final change = (trendByDate[dates.last]! - trendByDate[refKey]!).abs();
  return change < plateauThresholdKg;
}

DateTime _utc(String s) {
  final p = s.split('-');
  return DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

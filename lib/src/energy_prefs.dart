import 'package:shared_preferences/shared_preferences.dart';
import 'limits.dart';

// Energy-use inputs for the "Suggested limits" page (decision D4).
//
// Stored in SharedPreferences on the device only. They are personal health
// data (age, sex, energy use), so they are NEVER exported and are wiped by
// "Delete all data" (AppDatabase.deleteAllData calls EnergyPrefs.clear).
//
// All key names live here, in one place, so clear() cannot miss one.

/// Which energy-use source the user picked on the Suggested limits page.
enum EnergySource { myValue, estimate }

class EnergyInputs {
  final EnergySource? source;

  /// "My value": measured energy use in kcal and the weight at measurement.
  final double? measuredKcal;
  final double? measuredWeightKg;

  /// "Estimate": age in years, sex, activity level.
  final int? age;
  final Sex? sex;
  final Activity? activity;

  /// "Eat less by" in kcal (null = default 400).
  final int? deficitKcal;

  /// "Eat more by" in kcal (null = default 300). Kept apart from the deficit,
  /// so switching between Lose and Gain loses neither.
  final int? surplusKcal;

  /// Trend weight that the currently applied limits were based on. Used by
  /// [needsNewLimits]; null until the user pressed "Use these limits".
  final double? limitsBasisKg;

  const EnergyInputs({
    this.source,
    this.measuredKcal,
    this.measuredWeightKg,
    this.age,
    this.sex,
    this.activity,
    this.deficitKcal,
    this.surplusKcal,
    this.limitsBasisKg,
  });
}

abstract final class EnergyPrefs {
  static const keySource = 'energy.source';
  static const keyMeasuredKcal = 'energy.measuredKcal';
  static const keyMeasuredWeightKg = 'energy.measuredWeightKg';
  static const keyAge = 'energy.age';
  static const keySex = 'energy.sex';
  static const keyActivity = 'energy.activity';
  static const keyDeficitKcal = 'energy.deficitKcal';
  static const keySurplusKcal = 'energy.surplusKcal';
  static const keyLimitsBasisKg = 'energy.limitsBasisKg';

  static const allKeys = <String>[
    keySource,
    keyMeasuredKcal,
    keyMeasuredWeightKg,
    keyAge,
    keySex,
    keyActivity,
    keyDeficitKcal,
    keySurplusKcal,
    keyLimitsBasisKg,
  ];

  static T? _byName<T extends Enum>(List<T> values, String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return null;
  }

  static Future<EnergyInputs> load() async {
    final p = await SharedPreferences.getInstance();
    return EnergyInputs(
      source: _byName(EnergySource.values, p.getString(keySource)),
      measuredKcal: p.getDouble(keyMeasuredKcal),
      measuredWeightKg: p.getDouble(keyMeasuredWeightKg),
      age: p.getInt(keyAge),
      sex: _byName(Sex.values, p.getString(keySex)),
      activity: _byName(Activity.values, p.getString(keyActivity)),
      deficitKcal: p.getInt(keyDeficitKcal),
      surplusKcal: p.getInt(keySurplusKcal),
      limitsBasisKg: p.getDouble(keyLimitsBasisKg),
    );
  }

  /// Saves every field; `null` fields are removed.
  static Future<void> save(EnergyInputs e) async {
    final p = await SharedPreferences.getInstance();
    Future<void> put(String key, Object? value) async {
      if (value == null) {
        await p.remove(key);
      } else if (value is double) {
        await p.setDouble(key, value);
      } else if (value is int) {
        await p.setInt(key, value);
      } else if (value is Enum) {
        await p.setString(key, value.name);
      }
    }

    await put(keySource, e.source);
    await put(keyMeasuredKcal, e.measuredKcal);
    await put(keyMeasuredWeightKg, e.measuredWeightKg);
    await put(keyAge, e.age);
    await put(keySex, e.sex);
    await put(keyActivity, e.activity);
    await put(keyDeficitKcal, e.deficitKcal);
    await put(keySurplusKcal, e.surplusKcal);
    await put(keyLimitsBasisKg, e.limitsBasisKg);
  }

  /// Removes all energy inputs. Part of "Delete all data".
  static Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    for (final k in allKeys) {
      await p.remove(k);
    }
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tortotrack/src/energy_prefs.dart';
import 'package:tortotrack/src/limits.dart';

void main() {
  test('save / load / clear round trip', () async {
    SharedPreferences.setMockInitialValues({'other': 1});
    await EnergyPrefs.save(const EnergyInputs(
      source: EnergySource.estimate,
      measuredKcal: 2500,
      measuredWeightKg: 80,
      age: 45,
      sex: Sex.female,
      activity: Activity.medium,
      deficitKcal: 300,
      surplusKcal: 550,
      limitsBasisKg: 75.5,
    ));
    final e = await EnergyPrefs.load();
    expect(
        (e.source, e.measuredKcal, e.measuredWeightKg, e.age, e.sex,
            e.activity, e.deficitKcal, e.surplusKcal, e.limitsBasisKg),
        (EnergySource.estimate, 2500.0, 80.0, 45, Sex.female,
            Activity.medium, 300, 550, 75.5));

    await EnergyPrefs.clear();
    final p = await SharedPreferences.getInstance();
    expect(p.getKeys(), {'other'});
    expect((await EnergyPrefs.load()).age, isNull);
  });
}

import 'dart:math';

import 'package:flutter/foundation.dart';

/// Whether the app runs on invented data: it then uses a database file
/// ([demoDatabaseName]) and a settings file (demo_prefs.dart) of its own, and
/// fills the database at start if it is empty.
///
/// Strictly opt-in, for trying the app out during development:
///
///     flutter run --dart-define=DEMO_DATA=true
///
/// Without the flag, and in every release or profile build, the app starts
/// empty. Must stay a `const`: only then does the compiler drop the code
/// behind `if (seedDemoData)` from release builds.
const bool seedDemoData = kDebugMode && bool.fromEnvironment('DEMO_DATA');

/// Database file of a demo build. Keeps demo and real data apart, also on a
/// computer where the normal app is in use.
const String demoDatabaseName = 'tortotrack-demo.db';

/// One invented day. [weightKg] is `null` on days without weighing; [tallies]
/// belong to [demoCategories] by position, after the built-in categories.
typedef DemoDay = ({int daysAgo, double? weightKg, List<int> tallies});

/// Invented extra categories: a name too long for its line, a goal, and one
/// that is only counted.
const demoCategories = <({String name, String unit, int? number, bool goal})>[
  (
    name: 'Homemade granola with dried fruit',
    unit: '50 g',
    number: 1,
    goal: false
  ),
  (name: 'Vegetables', unit: '1 portion', number: 3, goal: true),
  (name: 'Coffee', unit: '150 ml', number: null, goal: false),
];

/// About four months of invented days, oldest first, the same on every call:
/// a slowly falling weight with a two-week rise, single days without weighing,
/// days without anything, and a break of 12 days after which the trend
/// restarts. Today has some tallies but no weight yet, to try out entering it.
List<DemoDay> demoDays() {
  final random = Random(7);
  final days = <DemoDay>[];
  var base = 84.0;
  for (var n = 120; n >= 0; n--) {
    base += n > 80 && n <= 94 ? 0.06 : -0.045;
    // Drawn on every day, so that the gaps do not shift the later values.
    final noise = (random.nextDouble() - 0.5) * 1.2;
    final tallies = [
      1 + random.nextInt(3), // oil
      random.nextInt(2), // nuts
      random.nextInt(3), // sweets
      random.nextInt(2), // granola
      1 + random.nextInt(4), // vegetables
      random.nextInt(4), // coffee
    ];
    final onBreak = n >= 41 && n <= 52;
    if (onBreak || n % 29 == 4) continue;
    days.add((
      daysAgo: n,
      weightKg: n == 0 || n % 13 == 6
          ? null
          : double.parse((base + noise).toStringAsFixed(1)),
      tallies: n == 0 ? const [1, 0, 0, 0, 1, 1] : tallies,
    ));
  }
  return days;
}

// Today and Graph must say the same about the current trend. Invented weights.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/graph_screen.dart';
import 'package:tortotrack/pages/today_screen.dart';
import 'package:tortotrack/src/theme.dart';
import 'package:tortotrack/widgets/turtle_shell.dart';

import 'today_test_utils.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetPrefs();
  });
  tearDown(resetPrefs);

  /// Weights on the [back] days before Dec 26 (0 = that day), falling.
  Map<String, double> falling(Iterable<int> back) => {
        for (final n in back)
          dateToString(DateTime(2026, 12, 26 - n)): 80 + n * 0.5,
      };

  // (case, weights, text on Today in kg, line on Graph in kg)
  final cases = <(String, Map<String, double>, String, String)>[
    (
      '1 day',
      {'2026-12-25': 82.0, '2026-12-26': 80.5},
      '−0.15 kg in 1 day',
      'This month: −0.15 kg',
    ),
    (
      '4 days',
      falling([4, 3, 2, 1, 0]),
      '−0.45 kg in 4 days',
      'This month: −0.45 kg',
    ),
    (
      '10 days',
      falling([for (var n = 10; n >= 0; n--) n]),
      '−1.79 kg/week',
      'This month: −2.07 kg  (−1.79 kg/week)',
    ),
    (
      'after a gap within the month',
      {'2026-12-01': 78.0, '2026-12-02': 78.0, '2026-12-25': 82.0,
        '2026-12-26': 80.5},
      '−0.15 kg in 1 day',
      'This month: −0.15 kg',
    ),
    (
      'with an entry after today',
      {'2026-12-25': 82.0, '2026-12-26': 80.5, '2026-12-29': 60.0},
      '−0.15 kg in 1 day',
      'This month: −0.15 kg',
    ),
  ];

  for (final lbs in [false, true]) {
    for (final (name, weights, todayKg, graphKg) in cases) {
      testWidgets('$name, ${lbs ? 'lbs' : 'kg'}', (tester) async {
        phoneView(tester);
        useLbsNotifier.value = lbs;
        monthNotifier.value = DateTime(2026, 12);
        final AppDatabase db = newTestDb();
        for (final MapEntry(:key, :value) in weights.entries) {
          await db.upsertEntry(key, value);
        }
        await tester.pumpWidget(MaterialApp(
          theme: buildTheme(Brightness.light),
          home: AppShell(
            today: TodayScreen(database: db, clock: () => fixedNow),
            list: const SizedBox(),
            graph: GraphScreen(database: db, clock: () => fixedNow),
          ),
        ));
        await tester.pumpAndSettle();
        final onToday =
            tester.widget<TurtleShell>(find.byType(TurtleShell)).rateText!;
        expect(find.text(onToday), findsOneWidget);

        await tester.tap(find.widgetWithText(Tab, 'Graph'));
        await tester.pumpAndSettle();
        final onGraph = visibleText(
            tester.widget<Text>(find.textContaining('This month: ')).data!);
        if (!lbs) {
          expect(onToday, todayKg);
          expect(onGraph, graphKg);
        }
        final bracket = RegExp(r'\((.*)\)$').firstMatch(onGraph)?.group(1);
        if (bracket != null) {
          expect(bracket, onToday);
        } else {
          // Not said twice: the month total is Today's change without days.
          expect(onGraph, 'This month: ${onToday.split(' in ').first}');
        }
        expect(onToday, contains(lbs ? 'lbs' : 'kg'));
        expect(onGraph, contains(lbs ? 'lbs' : 'kg'));
        await closeTestDb(tester, db);
      });
    }
  }
}

// Tab navigation rules of the app shell (owner bug report after v0.6.0):
// leaving the Settings tab returns it to its root page, re-tapping the active
// tab pops it to its root, and system back from a sub-page goes to the root.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/pages/why_screen.dart';
import 'package:tortotrack/src/theme.dart';

// Plain stand-ins for the tabs that need the database.
Widget _app() => MaterialApp(
      theme: buildTheme(Brightness.light),
      home: AppShell(
        today: const Center(child: Text('today stand-in')),
        list: const Center(child: Text('list stand-in')),
        graph: const Center(child: Text('graph stand-in')),
        deleteAllData: () async {},
      ),
    );

Finder _tab(String label) => find.widgetWithText(Tab, label);

/// The Settings root page is shown when its first entry is visible.
Finder get _settingsRoot => find.text('Suggested limits');

Future<void> _openWhyInSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app());
  await tester.pumpAndSettle();
  await tester.tap(_tab('Settings'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Why it works this way'));
  await tester.pumpAndSettle();
  expect(find.byType(WhyScreen), findsOneWidget);
  expect(_settingsRoot, findsNothing);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    goalNotifier.value = WeightGoal.lose;
    useLbsNotifier.value = false;
    decimalSeparatorNotifier.value = DecimalSeparator.dot;
  });

  for (final other in ['Today', 'List', 'Graph']) {
    testWidgets('leaving Settings for $other and coming back shows the root',
        (tester) async {
      await _openWhyInSettings(tester);
      await tester.tap(_tab(other));
      await tester.pumpAndSettle();
      await tester.tap(_tab('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(WhyScreen), findsNothing);
      expect(_settingsRoot, findsOneWidget);
    });
  }

  testWidgets('swiping away from Settings also resets it', (tester) async {
    await _openWhyInSettings(tester);
    await tester.fling(find.byType(TabBarView), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('graph stand-in'), findsOneWidget);
    await tester.tap(_tab('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(WhyScreen), findsNothing);
    expect(_settingsRoot, findsOneWidget);
  });

  testWidgets('re-tapping the active Settings tab pops to the root',
      (tester) async {
    await _openWhyInSettings(tester);
    await tester.tap(_tab('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(WhyScreen), findsNothing);
    expect(_settingsRoot, findsOneWidget);
  });

  testWidgets('re-tapping Settings on its root page keeps the root',
      (tester) async {
    await _openWhyInSettings(tester);
    await tester.tap(_tab('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(_tab('Settings'));
    await tester.pumpAndSettle();
    expect(_settingsRoot, findsOneWidget);
  });

  testWidgets('system back from a Settings sub-page goes to the root',
      (tester) async {
    await _openWhyInSettings(tester);
    // Same path as the Android back button.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(WhyScreen), findsNothing);
    expect(_settingsRoot, findsOneWidget);
    expect(find.byType(AppShell), findsOneWidget);
  });
}

// Widget tests for the update check (E25): Today banner (shows, Download,
// dismiss) and the About page (switch, button states). Every checker gets
// a fake fetcher, so nothing reaches the network.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/pages/about_screen.dart';
import 'package:tortotrack/pages/today_screen.dart';
import 'package:tortotrack/pages/why_screen.dart';
import 'package:tortotrack/src/theme.dart';
import 'package:tortotrack/src/update_check.dart';

import 'today_test_utils.dart';

String _tags(List<String> names) =>
    jsonEncode([for (final n in names) {'name': n}]);

void main() {
  late int calls;
  late List<Uri> opened;

  UpdateChecker checker(String body, {Completer<String>? wait}) =>
      UpdateChecker(
        currentVersion: '0.6.1',
        clock: () => fixedNow,
        fetch: () async {
          calls++;
          if (wait != null) return wait.future;
          return body;
        },
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetPrefs();
    calls = 0;
    opened = [];
    linkLauncher = (uri) async {
      opened.add(uri);
      return true;
    };
  });

  group('Today banner', () {
    late AppDatabase db;
    setUp(() {
      db = newTestDb();
      // The automatic check is off by default (E25); these tests switch it on.
      SharedPreferences.setMockInitialValues(
          {UpdateChecker.keyAutoCheck: true});
    });

    Future<void> pumpToday(WidgetTester tester, UpdateChecker? c) async {
      phoneView(tester);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: TodayScreen(
            database: db,
            clock: () => fixedNow,
            checkNewLimits: () async => false,
            updateChecker: c,
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('shows a newer version; Download opens releases', (
      tester,
    ) async {
      await pumpToday(tester, checker(_tags(['v0.6.2', 'v0.6.1'])));
      expect(find.text('tortotrack v0.6.2 is available'), findsOneWidget);
      await tester.tap(find.byKey(const Key('updateDownload')));
      await tester.pump();
      expect(opened, [Uri.parse(releasesUrl)]);
      expect(calls, 1);
      await closeTestDb(tester, db);
    });

    testWidgets('dismiss hides it for this version, also after restart', (
      tester,
    ) async {
      await pumpToday(tester, checker(_tags(['v0.6.2'])));
      await tester.tap(find.byKey(const Key('updateDismiss')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('todayUpdateBanner')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await pumpToday(tester, checker(_tags(['v0.6.2'])));
      expect(find.byKey(const Key('todayUpdateBanner')), findsNothing);
      await closeTestDb(tester, db);
    });

    testWidgets('no banner when up to date, on failure or without checker', (
      tester,
    ) async {
      await pumpToday(tester, checker(_tags(['v0.6.1'])));
      expect(find.byKey(const Key('todayUpdateBanner')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      SharedPreferences.setMockInitialValues(
          {UpdateChecker.keyAutoCheck: true});
      await pumpToday(tester, checker('<html>'));
      expect(find.byKey(const Key('todayUpdateBanner')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await pumpToday(tester, null);
      expect(find.byKey(const Key('todayUpdateBanner')), findsNothing);
      await closeTestDb(tester, db);
    });

    testWidgets('default (switch untouched): no request, no banner', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await pumpToday(tester, checker(_tags(['v9.0.0'])));
      expect(calls, 0);
      expect(find.byKey(const Key('todayUpdateBanner')), findsNothing);
      await closeTestDb(tester, db);
    });

    testWidgets('setting off: no request, no banner', (tester) async {
      SharedPreferences.setMockInitialValues({
        UpdateChecker.keyAutoCheck: false,
      });
      await pumpToday(tester, checker(_tags(['v9.0.0'])));
      expect(calls, 0);
      expect(find.byKey(const Key('todayUpdateBanner')), findsNothing);
      await closeTestDb(tester, db);
    });
  });

  group('About page', () {
    Future<void> pumpAbout(WidgetTester tester, UpdateChecker c) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: AboutScreen(updateChecker: c)),
      ));
      await tester.pumpAndSettle();
    }

    String? result(WidgetTester tester) {
      final f = find.byKey(const Key('updateResult'));
      return f.evaluate().isEmpty ? null : tester.widget<Text>(f).data;
    }

    testWidgets('button: checking, then new version with Download', (
      tester,
    ) async {
      final wait = Completer<String>();
      await pumpAbout(tester, checker('', wait: wait));
      expect(calls, 0, reason: 'About alone never asks GitHub');
      expect(find.text(updatePrivacyText), findsOneWidget);
      expect(
        updatePrivacyText,
        'Optional: checks GitHub for a new version. No personal data is sent.',
      );
      await tester.tap(find.byKey(const Key('updateCheckNow')));
      await tester.pump();
      expect(find.text('Checking…'), findsOneWidget);
      final button = tester.widget<OutlinedButton>(
        find.byKey(const Key('updateCheckNow')),
      );
      expect(button.onPressed, isNull);
      wait.complete(_tags(['v0.7.0']));
      await tester.pumpAndSettle();
      expect(result(tester), 'tortotrack v0.7.0 is available.');
      await tester.tap(find.text('Download'));
      await tester.pump();
      expect(opened, [Uri.parse(releasesUrl)]);
    });

    testWidgets('button: up to date', (tester) async {
      await pumpAbout(tester, checker(_tags(['v0.6.1', 'v0.5.0'])));
      await tester.tap(find.byKey(const Key('updateCheckNow')));
      await tester.pumpAndSettle();
      expect(result(tester), startsWith('Up to date'));
      expect(find.text('Download'), findsNothing);
    });

    testWidgets("button: couldn't check", (tester) async {
      await pumpAbout(tester, checker('nonsense'));
      await tester.tap(find.byKey(const Key('updateCheckNow')));
      await tester.pumpAndSettle();
      expect(result(tester), "Couldn't check. Try again later.");
      expect(find.text('Check for updates'), findsOneWidget);
    });

    testWidgets('switch is off by default and stores on', (tester) async {
      final c = checker('');
      await pumpAbout(tester, c);
      final sw = find.byKey(const Key('updateAutoSwitch'));
      expect(tester.widget<Switch>(sw).value, isFalse);
      expect(await c.autoCheckEnabled(), isFalse);
      await tester.tap(sw);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(sw).value, isTrue);
      expect(await c.autoCheckEnabled(), isTrue);
      expect(calls, 0, reason: 'switching on does not fetch by itself');
    });

    testWidgets('logo credit is shown', (tester) async {
      await pumpAbout(tester, checker(''));
      expect(find.text(logoCreditText), findsOneWidget);
      expect(logoCreditText, "Logo: CosmicMara (drawn by the app's owner)");
    });
  });
}

// "tortotrack can't reach the internet" on About: when it appears, what its
// buttons do, and the one repeated check after returning from the settings.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tortotrack/pages/about_screen.dart';
import 'package:tortotrack/src/theme.dart';
import 'package:tortotrack/src/update_check.dart';

import 'golden_fonts.dart';

const _dns = SocketException(
  "Failed host lookup: 'api.github.com'",
  osError: OSError('No address associated with hostname', 7),
);

void main() {
  // Real glyph widths, needed for the 320 dp test.
  setUpAll(loadAppFonts);

  const upToDate = '[{"name":"v0.6.1"}]';
  final title = find.text(networkDialogTitle);
  final openButton = find.byKey(const Key('networkDialogOpen'));
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  late int checks;
  late int opened;
  late Object? error; // thrown by the check; null = it works
  late bool canOpen;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    checks = 0;
    opened = 0;
    error = _dns;
    canOpen = true;
  });

  Future<void> pumpAbout(
    WidgetTester tester, {
    Size size = const Size(390, 1400),
    double textScale = 1,
    Future<String> Function()? fetch,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: AboutScreen(
          updateChecker: UpdateChecker(
            currentVersion: '0.6.1',
            fetch: () async {
              checks++;
              if (fetch != null) return fetch();
              if (error case final e?) throw e;
              return upToDate;
            },
          ),
          openNetworkSettings: () async {
            opened++;
            return canOpen;
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> check(WidgetTester tester) async {
    final button = find.byKey(const Key('updateCheckNow'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Future<void> leaveAndReturn(WidgetTester tester) async {
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
  }

  String result(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('updateResult'))).data!;

  testWidgets('DNS failure: exact texts; Not now only closes', (tester) async {
    await pumpAbout(tester);
    expect(title, findsNothing);
    await check(tester);
    expect(find.text("tortotrack can't reach the internet"), findsOneWidget);
    expect(
      find.text(
        'Your phone may be blocking it for this app. If the settings show '
        '"Allow network access", turn it on. If you are offline, connect '
        'first.',
      ),
      findsOneWidget,
    );
    expect(find.text('Open settings'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(title, findsNothing);
    // Reason and code stay under the button.
    expect(result(tester), startsWith('No connection to GitHub.'));
    expect(find.text('Code: DNS 7'), findsOneWidget);
    await leaveAndReturn(tester);
    expect((opened, checks), (0, 1));
  }, variant: android);

  testWidgets('Open settings: one more check after returning, not two', (
    tester,
  ) async {
    await pumpAbout(tester);
    await check(tester);
    await tester.tap(openButton);
    await tester.pumpAndSettle();
    expect(title, findsNothing);
    expect((opened, checks), (1, 1), reason: 'waits for the return');
    error = null;
    await leaveAndReturn(tester);
    expect(checks, 2);
    expect(result(tester), startsWith('Up to date'));
    await leaveAndReturn(tester);
    expect(checks, 2);
  }, variant: android);

  testWidgets('still no connection after returning: text, but no new dialog', (
    tester,
  ) async {
    await pumpAbout(tester);
    await check(tester);
    await tester.tap(openButton);
    await tester.pumpAndSettle();
    await leaveAndReturn(tester);
    expect(checks, 2);
    expect(title, findsNothing);
    expect(find.text('Code: DNS 7'), findsOneWidget);
    // Asking again by hand shows it again.
    await check(tester);
    expect(title, findsOneWidget);
  }, variant: android);

  testWidgets('settings cannot be opened: message, no later check', (
    tester,
  ) async {
    canOpen = false;
    await pumpAbout(tester);
    await check(tester);
    await tester.tap(openButton);
    await tester.pumpAndSettle();
    expect(find.text(settingsNotOpenedText), findsOneWidget);
    await leaveAndReturn(tester);
    expect(checks, 1);
  }, variant: android);

  testWidgets('no dialog when the page is gone before the answer', (
    tester,
  ) async {
    final wait = Completer<String>();
    await pumpAbout(tester, fetch: () => wait.future);
    await tester.tap(find.byKey(const Key('updateCheckNow')));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: Text('elsewhere')));
    wait.completeError(_dns);
    await tester.pumpAndSettle();
    expect(title, findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('page left while in the settings: no check on return', (
    tester,
  ) async {
    await pumpAbout(tester);
    await check(tester);
    await tester.tap(openButton);
    await tester.pumpAndSettle();
    expect((opened, checks), (1, 1));
    await tester.pumpWidget(const MaterialApp(home: Text('elsewhere')));
    await leaveAndReturn(tester);
    expect(checks, 1);
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('no dialog for any other failure or a working check', (
    tester,
  ) async {
    for (final e in <Object?>[
      null,
      const UpdateHttpStatusException(403, rateLimited: true),
      const UpdateHttpStatusException(500),
      const FormatException('x'),
      const HandshakeException('x'),
      TimeoutException('x'),
    ]) {
      error = e;
      await tester.pumpWidget(const SizedBox());
      await pumpAbout(tester);
      await check(tester);
      expect(find.byKey(const Key('updateResult')), findsOneWidget);
      expect(title, findsNothing, reason: '$e');
    }
  }, variant: android);

  testWidgets('never on other platforms', (tester) async {
    await pumpAbout(tester);
    await check(tester);
    expect(find.text('Code: DNS 7'), findsOneWidget);
    expect(title, findsNothing);
  },
      variant: TargetPlatformVariant(
          {...TargetPlatform.values}..remove(TargetPlatform.android)));

  testWidgets('Open settings stands out; on one line and right-aligned at '
      '320 dp with 200 % text', (tester) async {
    await pumpAbout(tester, size: const Size(320, 1400), textScale: 2);
    await tester.ensureVisible(find.text('Check for updates'));
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();

    expect(tester.widget(openButton), isA<FilledButton>());
    final open = tester.getRect(openButton);
    final notNow =
        tester.getRect(find.widgetWithText(TextButton, 'Not now'));
    expect(open.right, moreOrLessEquals(notNow.right));
    // One line: 15 px text at 200 % is about 36 px high, two lines are 72.
    expect(tester.getSize(find.text('Open settings')).height, lessThan(50));
  }, variant: android);

  testWidgets('320 dp with 200 % text: no overflow, buttons reachable', (
    tester,
  ) async {
    await pumpAbout(tester, size: const Size(320, 640), textScale: 2);
    await check(tester);
    expect(tester.takeException(), isNull);
    expect(title, findsOneWidget);
    await tester.tap(openButton);
    await tester.pumpAndSettle();
    expect(opened, 1);
  }, variant: android);
}

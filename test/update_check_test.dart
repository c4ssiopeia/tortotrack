// Unit tests for the update check (E25): version compare, tag parsing,
// 24 h throttle, setting, and the real fetcher against a LOCAL test server
// (127.0.0.1) — no test ever reaches GitHub.
//
// No widget binding here on purpose: flutter_test's binding replaces
// HttpClient with one that answers 400 to everything.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tortotrack/src/update_check.dart';

String tags(List<String> names) =>
    jsonEncode([for (final n in names) {'name': n, 'commit': {'sha': 'x'}}]);

/// Fake [TagFetcher] that counts calls.
class FakeFetch {
  FakeFetch([this.body = '[]', this.error]);
  String body;
  Object? error;
  int calls = 0;
  Future<String> call() async {
    calls++;
    final e = error;
    if (e != null) throw e;
    return body;
  }
}

void main() {
  group('SemVer', () {
    test('compares numerically, not as text', () {
      final a = SemVer.tryParse('0.10.0')!;
      final b = SemVer.tryParse('0.9.9')!;
      expect(a > b, isTrue);
      expect(b > a, isFalse);
      expect(SemVer.tryParse('1.0.0')! > SemVer.tryParse('0.99.99')!, isTrue);
      expect(SemVer.tryParse('0.6.2')! > SemVer.tryParse('0.6.1')!, isTrue);
      expect(SemVer.tryParse('0.6.1')! > SemVer.tryParse('0.6.1')!, isFalse);
      expect(SemVer.tryParse('v0.6.1'), SemVer.tryParse('0.6.1'));
      expect(SemVer.tryParse('0.7.0')! > SemVer.tryParse('0.6.9')!, isTrue);
    });

    test('rejects garbage, pre-releases and huge numbers', () {
      for (final s in [
        '',
        '1.2',
        '1.2.3.4',
        'v1.2.3-rc1',
        '1.2.3+5',
        ' 1.2.3',
        'x1.2.3',
        '1.2.x',
        '1234567890.0.0',
        '١.٢.٣', // Arabic-Indic digits
      ]) {
        expect(SemVer.tryParse(s), isNull, reason: s);
      }
    });
  });

  group('newestReleaseTag', () {
    test('picks the highest plain vX.Y.Z tag', () {
      expect(
        newestReleaseTag(
          tags(['v0.6.1', 'v0.10.0', 'v0.9.0', 'v1.0.0-rc1', 'latest', 'v2']),
        ).toString(),
        '0.10.0',
      );
    });

    test('ignores prerelease-only and unprefixed tags', () {
      expect(newestReleaseTag(tags(['v1.0.0-beta', '1.0.0', 'v1.0.0 '])),
          isNull);
    });

    test('empty list, garbage and wrong shapes give null', () {
      for (final body in [
        '',
        '[]',
        'not json',
        '{"name": "v9.9.9"}',
        '[1, "v9.9.9", null, {"name": 3}, {"nom": "v9.9.9"}]',
        '<html>rate limited</html>',
      ]) {
        expect(newestReleaseTag(body), isNull, reason: body);
      }
    });

    test('skips bad items but keeps good ones', () {
      expect(
        newestReleaseTag('[null, {"name": ["v9.0.0"]}, {"name": "v0.7.0"}]')
            .toString(),
        '0.7.0',
      );
    });

    test('huge input: thousands of tags and absurd numbers', () {
      final names = [
        for (var i = 0; i < 5000; i++) 'v0.$i.0',
        'v99999999999999999999.0.0',
      ];
      expect(newestReleaseTag(tags(names)).toString(), '0.4999.0');
    });
  });

  group('UpdateChecker', () {
    final t0 = DateTime(2026, 12, 27, 9);
    late DateTime now;
    late FakeFetch fetch;
    UpdateChecker checker() => UpdateChecker(
      currentVersion: '0.6.1',
      fetch: fetch.call,
      clock: () => now,
    );

    setUp(() {
      // Switched on: the default is off (E25), tested separately below.
      SharedPreferences.setMockInitialValues({UpdateChecker.keyAutoCheck: true});
      now = t0;
      fetch = FakeFetch(tags(['v0.6.1', 'v0.6.2']));
    });

    test('checkNow: available / up to date / unknown', () async {
      var r = await checker().checkNow();
      expect(r.status, UpdateStatus.available);
      expect(r.latest.toString(), '0.6.2');
      fetch.body = tags(['v0.6.1', 'v0.6.0']);
      r = await checker().checkNow();
      expect(r.status, UpdateStatus.upToDate);
      fetch.body = 'garbage';
      expect((await checker().checkNow()).status, UpdateStatus.unknown);
      fetch.error = const SocketException('offline');
      expect((await checker().checkNow()).status, UpdateStatus.unknown);
      fetch.error = StateError('anything');
      expect((await checker().checkNow()).status, UpdateStatus.unknown);
    });

    test('setting defaults to OFF: no request on start (E25)', () async {
      expect(UpdateChecker.autoCheckDefault, isFalse);
      // A fresh store = an install that never touched the switch.
      SharedPreferences.setMockInitialValues({});
      expect(await checker().autoCheckEnabled(), isFalse);
      expect(await checker().autoCheck(), isNull);
      now = now.add(const Duration(days: 30));
      expect(await checker().autoCheck(), isNull);
      expect(fetch.calls, 0);
    });

    test('setting off: no request at all', () async {
      await checker().setAutoCheck(false);
      expect(await checker().autoCheck(), isNull);
      now = now.add(const Duration(days: 30));
      expect(await checker().autoCheck(), isNull);
      expect(fetch.calls, 0);
    });

    test('at most one request per 24 h; banner stays in between', () async {
      expect((await checker().autoCheck()).toString(), '0.6.2');
      expect(fetch.calls, 1);
      now = t0.add(const Duration(hours: 23, minutes: 59));
      expect((await checker().autoCheck()).toString(), '0.6.2');
      expect(fetch.calls, 1);
      now = t0.add(const Duration(hours: 24));
      await checker().autoCheck();
      expect(fetch.calls, 2);
    });

    test('a failed check also waits 24 h (no retry on every start)', () async {
      fetch.error = const SocketException('offline');
      expect(await checker().autoCheck(), isNull);
      now = t0.add(const Duration(hours: 1));
      expect(await checker().autoCheck(), isNull);
      expect(fetch.calls, 1);
    });

    test('clock set back: checks again', () async {
      await checker().autoCheck();
      now = t0.subtract(const Duration(days: 2));
      await checker().autoCheck();
      expect(fetch.calls, 2);
    });

    test('dismiss hides this version only', () async {
      final c = checker();
      final v = await c.autoCheck();
      await c.dismiss(v!);
      expect(await c.pendingUpdate(), isNull);
      now = t0.add(const Duration(days: 1));
      fetch.body = tags(['v0.7.0']);
      expect((await c.autoCheck()).toString(), '0.7.0');
    });

    test('wrongly typed stored values do not break the start', () async {
      SharedPreferences.setMockInitialValues({
        UpdateChecker.keyAutoCheck: 'yes',
        UpdateChecker.keyLastCheckMs: 'soon',
      });
      expect(await checker().autoCheck(), isNull);
    });
  });

  group('fetchTagsBody (local server)', () {
    late HttpServer server;
    late List<HttpHeaders> seen;
    late void Function(HttpRequest) handle;

    setUp(() async {
      seen = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) {
        seen.add(req.headers);
        handle(req);
      });
    });
    tearDown(() => server.close(force: true));

    Uri url() => Uri.parse('http://127.0.0.1:${server.port}/tags');

    test('sends only Accept and User-Agent, returns the body', () async {
      handle = (req) => req.response
        ..write(tags(['v0.6.2']))
        ..close();
      final body = await fetchTagsBody(uri: url());
      expect(newestReleaseTag(body).toString(), '0.6.2');
      final h = seen.single;
      expect(h.value('accept'), 'application/vnd.github+json');
      expect(h.value('user-agent'), 'tortotrack');
      final names = <String>[];
      h.forEach((name, _) => names.add(name));
      // Host is part of every HTTP/1.1 request; nothing else may be added.
      expect(names.toSet(), {'accept', 'user-agent', 'host'});
    });

    test('non-200 and redirects fail', () async {
      handle = (req) => req.response
        ..statusCode = 403
        ..close();
      await expectLater(fetchTagsBody(uri: url()), throwsA(anything));
      // The redirect target is this local server and would answer 200 with a
      // valid tag list: only a client that refuses redirects still throws,
      // and it must not send a second request.
      handle = (req) {
        if (req.uri.path == '/other') {
          req.response
            ..write(tags(['v9.9.9']))
            ..close();
          return;
        }
        req.response
          ..statusCode = 302
          ..headers.set('location', '/other')
          ..close();
      };
      await expectLater(fetchTagsBody(uri: url()), throwsA(anything));
      expect(seen, hasLength(2));
    });

    test('responses above the cap fail', () async {
      handle = (req) => req.response
        ..write('x' * 2000)
        ..close();
      await expectLater(
        fetchTagsBody(uri: url(), maxBytes: 1000),
        throwsA(isA<HttpException>()),
      );
      // Chunked (no Content-Length) is cut while streaming, too.
      handle = (req) async {
        req.response.bufferOutput = false;
        for (var i = 0; i < 20; i++) {
          req.response.write('y' * 100);
          await req.response.flush();
        }
        await req.response.close();
      };
      await expectLater(
        fetchTagsBody(uri: url(), maxBytes: 1000),
        throwsA(isA<HttpException>()),
      );
      handle = (req) => req.response
        ..write('x' * 1000)
        ..close();
      expect(await fetchTagsBody(uri: url(), maxBytes: 1000), hasLength(1000));
    });

    test('times out on a server that never answers', () async {
      handle = (_) {}; // never responds
      await expectLater(
        fetchTagsBody(uri: url(), timeout: const Duration(milliseconds: 200)),
        throwsA(anything),
      );
    });

    test('production constants', () {
      expect(updateTagsUri.scheme, 'https');
      expect(updateTagsUri.host, 'api.github.com');
      expect(updateTagsUri.path, '/repos/c4ssiopeia/tortotrack/tags');
      expect(releasesUrl,
          'https://github.com/c4ssiopeia/tortotrack/releases/latest');
      expect(updateTimeout, const Duration(seconds: 10));
      expect(maxResponseBytes, 64 * 1024);
      expect(autoCheckInterval, const Duration(hours: 24));
    });
  });
}

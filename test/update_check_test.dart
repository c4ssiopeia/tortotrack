// Unit tests for the update check (E25): version compare, tag parsing,
// 24 h throttle, setting, and the real fetcher against a LOCAL test server
// (127.0.0.1) — no test ever reaches GitHub.
//
// No widget binding here on purpose: flutter_test's binding replaces
// HttpClient with one that answers 400 to everything.
import 'dart:async';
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

  group('releaseFromLocation', () {
    const base = 'https://github.com/c4ssiopeia/tortotrack/releases/tag/';

    test('accepts exactly a release tag of this repository', () {
      expect(releaseFromLocation('${base}v0.7.0').toString(), '0.7.0');
      expect(releaseFromLocation('${base}v0.10.12').toString(), '0.10.12');
    });

    test('rejects everything else', () {
      for (final l in [
        null,
        '',
        base,
        '${base}0.7.0',
        '${base}v0.7',
        '${base}v0.7.0-rc1',
        '${base}v0.7.0/',
        '${base}v0.7.0?x=1',
        '${base}v0.7.0#x',
        '${base}v0.7.0\n',
        ' ${base}v0.7.0',
        '${base}v1234567890.0.0',
        '/c4ssiopeia/tortotrack/releases/tag/v0.7.0',
        'http://github.com/c4ssiopeia/tortotrack/releases/tag/v0.7.0',
        'https://github.com.example.org/c4ssiopeia/tortotrack/releases/tag/v0.7.0',
        'https://example.org/c4ssiopeia/tortotrack/releases/tag/v0.7.0',
        'https://githubxcom/c4ssiopeia/tortotrack/releases/tag/v0.7.0',
        'https://github.com/other/tortotrack/releases/tag/v9.9.9',
        'https://github.com/c4ssiopeia/tortotrack/releases',
        'https://github.com/login',
      ]) {
        expect(releaseFromLocation(l), isNull, reason: '$l');
      }
    });
  });

  test('only the real app has the real fallback', () {
    expect(UpdateChecker(currentVersion: '0.7.1').releaseFetcher,
        fetchLatestRelease);
    expect(
        UpdateChecker(currentVersion: '0.7.1', fetch: () async => '[]')
            .releaseFetcher,
        isNull);
  });

  test('timeout by number, and a connection closed too early', () {
    expect(
        describeUpdateError(const SocketException('Verbindung',
            osError: OSError('Zeitüberschreitung', 110))).failure,
        UpdateFailure.timeout);
    final closed = describeUpdateError(const HttpException(
        'Connection closed before full header was received'));
    expect(closed.failure, UpdateFailure.noConnection);
    expect(closed.code, 'Closed');
  });

  group('describeUpdateError', () {
    void check(Object e, UpdateFailure failure, String code) {
      final d = describeUpdateError(e);
      expect(d.failure, failure, reason: '$e');
      expect(d.code, code, reason: '$e');
    }

    test('no connection, with the system error number', () {
      check(
        const SocketException(
          "Failed host lookup: 'api.github.com'",
          osError: OSError('No address associated with hostname', 7),
        ),
        UpdateFailure.noConnection,
        'DNS 7',
      );
      check(
        const SocketException(
          'Connection failed',
          osError: OSError('Network is unreachable', 101),
        ),
        UpdateFailure.noConnection,
        'Network 101',
      );
      check(
        const SocketException('offline'),
        UpdateFailure.noConnection,
        'Network',
      );
    });

    test('every kind of timeout', () {
      check(TimeoutException('x'), UpdateFailure.timeout, 'Timeout');
      // HttpClient.connectionTimeout reports a SocketException.
      check(
        const SocketException('HTTP connection timed out after 0:00:10.000000'),
        UpdateFailure.timeout,
        'Timeout',
      );
      check(
        const SocketException(
          'Connection failed',
          osError: OSError('Connection timed out', 110),
        ),
        UpdateFailure.timeout,
        'Timeout',
      );
    });

    test('secure connection, with the certificate problem', () {
      check(
        const HandshakeException(
          'Handshake error in client',
          OSError(
            'CERTIFICATE_VERIFY_FAILED: certificate is not yet valid'
                '(handshake.cc:298)',
            268435581,
          ),
        ),
        UpdateFailure.secureConnection,
        'TLS: certificate is not yet valid',
      );
      check(
        const HandshakeException('Connection terminated during handshake'),
        UpdateFailure.secureConnection,
        'TLS',
      );
    });

    test('HTTP status and rate limit', () {
      check(
        const UpdateHttpStatusException(403, rateLimited: true),
        UpdateFailure.rateLimit,
        'HTTP 403',
      );
      check(
        const UpdateHttpStatusException(404),
        UpdateFailure.httpStatus,
        'HTTP 404',
      );
    });

    test('anything else is an unexpected answer', () {
      for (final e in [
        const HttpException('response too large'),
        const FormatException('x'),
        StateError('x'),
      ]) {
        check(e, UpdateFailure.unexpectedAnswer, 'Answer');
      }
    });
  });

  group('checkNow: reason and fallback', () {
    late FakeFetch api;
    late int releaseCalls;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      api = FakeFetch(tags(['v0.6.2']));
      releaseCalls = 0;
    });

    UpdateChecker checker(
      Future<SemVer> Function()? release, {
      Duration total = const Duration(seconds: 5),
    }) => UpdateChecker(
      currentVersion: '0.6.1',
      fetch: api.call,
      fetchRelease: release == null
          ? null
          : () {
              releaseCalls++;
              return release();
            },
      totalTimeout: total,
    );

    Future<SemVer> v070() async => const SemVer(0, 7, 0);

    test('unreachable: only if every request failed to connect', () async {
      const offline = SocketException('offline');
      Future<bool> unreachable(Future<SemVer> Function()? release) async =>
          (await checker(release).checkNow()).unreachable;

      api.error = offline;
      expect(await unreachable(null), isTrue);
      expect(await unreachable(() async => throw offline), isTrue);
      // One answer, even a bad one, proves that the app has internet.
      expect(
          await unreachable(
              () async => throw const UpdateHttpStatusException(500)),
          isFalse);
      expect(await unreachable(v070), isFalse);
      api.error = const UpdateHttpStatusException(500);
      expect(await unreachable(() async => throw offline), isFalse);
      expect(await unreachable(null), isFalse);
    });

    test('API answers: no second request, no failure', () async {
      final r = await checker(v070).checkNow();
      expect(r.latest.toString(), '0.6.2');
      expect(r.failure, isNull);
      expect(r.code, isNull);
      expect(releaseCalls, 0);
    });

    test('API fails: the release page gives and stores the version', () async {
      final failures = <Object?>[
        const UpdateHttpStatusException(403, rateLimited: true),
        const UpdateHttpStatusException(404),
        const HandshakeException('x'),
        TimeoutException('x'),
        const HttpException('response too large'),
        null, // answered, but without any release tag
      ];
      for (final e in failures) {
        SharedPreferences.setMockInitialValues({});
        api
          ..error = e
          ..body = '[]';
        final c = checker(v070);
        final r = await c.checkNow();
        expect(r.status, UpdateStatus.available, reason: '$e');
        expect(r.latest.toString(), '0.7.0', reason: '$e');
        expect(r.failure, isNull, reason: '$e');
        expect((await c.pendingUpdate()).toString(), '0.7.0', reason: '$e');
      }
      expect(releaseCalls, failures.length);
    });

    test('no connection to the API: the release page is asked too', () async {
      // E.g. a DNS filter that blocks only api.github.com.
      api.error = const SocketException(
        "Failed host lookup: 'api.github.com'",
        osError: OSError('No address associated with hostname', 7),
      );
      final r = await checker(v070).checkNow();
      expect(r.status, UpdateStatus.available);
      expect(r.latest.toString(), '0.7.0');
      expect(r.failure, isNull);
      expect(releaseCalls, 1);
    });

    test('offline: both fail, the first reason is reported', () async {
      api.error = const SocketException(
        "Failed host lookup: 'api.github.com'",
        osError: OSError('No address associated with hostname', 7),
      );
      final r = await checker(
        () async => throw const UpdateHttpStatusException(500),
      ).checkNow();
      expect(r.status, UpdateStatus.unknown);
      expect(r.failure, UpdateFailure.noConnection);
      expect(r.code, 'DNS 7');
      expect(releaseCalls, 1);
    });

    test('both fail: the first reason is reported', () async {
      api.error = const UpdateHttpStatusException(403, rateLimited: true);
      final r = await checker(
        () async => throw const SocketException('offline'),
      ).checkNow();
      expect(r.status, UpdateStatus.unknown);
      expect(r.failure, UpdateFailure.rateLimit);
      expect(r.code, 'HTTP 403');
      expect(releaseCalls, 1);
    });

    test('a hanging API ends at the overall limit', () async {
      final r = await UpdateChecker(
        currentVersion: '0.6.1',
        fetch: () => Completer<String>().future,
        fetchRelease: v070,
        totalTimeout: const Duration(milliseconds: 50),
      ).checkNow();
      expect(r.failure, UpdateFailure.timeout);
      expect(r.code, 'Timeout');
    });

    test('a hanging fallback ends too and keeps the first reason', () async {
      api.error = const UpdateHttpStatusException(500);
      final r = await checker(
        () => Completer<SemVer>().future,
        total: const Duration(milliseconds: 50),
      ).checkNow();
      expect(r.failure, UpdateFailure.httpStatus);
      expect(r.code, 'HTTP 500');
    });

    test('the automatic check stays silent on every failure', () async {
      SharedPreferences.setMockInitialValues({UpdateChecker.keyAutoCheck: true});
      api.error = const UpdateHttpStatusException(500);
      expect(
        await checker(() async => throw const FormatException('x')).autoCheck(),
        isNull,
      );
    });
  });

  group('fetchLatestRelease (local server)', () {
    late HttpServer server;
    late List<HttpRequest> seen;
    late void Function(HttpRequest) handle;

    setUp(() async {
      seen = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) {
        seen.add(req);
        handle(req);
      });
    });
    tearDown(() => server.close(force: true));

    Uri url() => Uri.parse('http://127.0.0.1:${server.port}/latest');
    void Function(HttpRequest) redirect(String to, [int status = 302]) =>
        (req) => req.response
          ..statusCode = status
          ..headers.set('location', to)
          ..close();

    test('reads Location, does not follow it, sends two headers', () async {
      handle = redirect(
        'https://github.com/c4ssiopeia/tortotrack/releases/tag/v0.7.0',
      );
      expect((await fetchLatestRelease(uri: url())).toString(), '0.7.0');
      final names = <String>[];
      seen.single.headers.forEach((name, _) => names.add(name));
      expect(names.toSet(), {'accept', 'user-agent', 'host'});
      expect(seen.single.headers.value('user-agent'), 'tortotrack');
    });

    test('a foreign target is refused and not requested', () async {
      handle = redirect('http://127.0.0.1:${server.port}/other');
      await expectLater(
        fetchLatestRelease(uri: url()),
        throwsA(isA<FormatException>()),
      );
      expect(seen, hasLength(1));
    });

    test('no redirect: the status is reported', () async {
      handle = (req) => req.response
        ..statusCode = 404
        ..close();
      await expectLater(
        fetchLatestRelease(uri: url()),
        throwsA(
          isA<UpdateHttpStatusException>().having(
            (e) => e.statusCode,
            'statusCode',
            404,
          ),
        ),
      );
    });

    test('times out on a server that never answers', () async {
      handle = (_) {};
      await expectLater(
        fetchLatestRelease(
          uri: url(),
          timeout: const Duration(milliseconds: 200),
        ),
        throwsA(isA<TimeoutException>()),
      );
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

    test('403/429 count as rate limit only with the limit headers', () async {
      Future<bool> limited(int status, Map<String, String> headers) async {
        handle = (req) {
          headers.forEach(req.response.headers.set);
          req.response
            ..statusCode = status
            ..close();
        };
        try {
          await fetchTagsBody(uri: url());
        } on UpdateHttpStatusException catch (e) {
          expect(e.statusCode, status);
          return e.rateLimited;
        }
        fail('no exception');
      }

      expect(await limited(403, {'x-ratelimit-remaining': '0'}), isTrue);
      expect(await limited(429, {'retry-after': '60'}), isTrue);
      expect(await limited(403, {'x-ratelimit-remaining': '12'}), isFalse);
      expect(await limited(403, {}), isFalse);
      expect(await limited(404, {'x-ratelimit-remaining': '0'}), isFalse);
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
      expect(latestReleaseUri, Uri.parse(releasesUrl));
      expect(updateTimeout, const Duration(seconds: 10));
      expect(updateTotalTimeout, const Duration(seconds: 15));
      expect(maxResponseBytes, 64 * 1024);
      expect(autoCheckInterval, const Duration(hours: 24));
    });
  });
}

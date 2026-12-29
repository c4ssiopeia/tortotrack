// Update check (decision E25): asks GitHub whether a newer tortotrack
// version exists. The owner asked for it; it is off by default (setting on
// About) and otherwise runs only when the button there is tapped.
//
// What is sent: one GET to the public GitHub tags API of the repository,
// with only the headers `Accept` and `User-Agent: tortotrack`. If that fails
// for any reason, one GET with the same headers to the repository's "latest
// release" page on github.com, whose redirect names the newest version (a
// DNS filter, for example, may block only the API's address). Nothing about
// the user, the device or the data is sent; no cookie, no token, no app
// version (the comparison happens on the phone).
//
// Versions are the repository's git tags vX.Y.Z; the APKs are attached to
// the GitHub Release of each tag.
//
// Every failure (no network, timeout, HTTP error, too big, bad JSON) ends
// as "unknown" plus the reason. Only the button on About shows the reason;
// the automatic check stays silent and must never disturb the app.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// GitHub API endpoint with the repository's tags (100 per page: one page
/// is enough for this repository for years; see [maxResponseBytes]).
final Uri updateTagsUri = Uri.parse(
  'https://api.github.com/repos/c4ssiopeia/tortotrack/tags?per_page=100',
);

/// Page of the newest GitHub Release with the APK (opened in the browser,
/// https only).
const String releasesUrl =
    'https://github.com/c4ssiopeia/tortotrack/releases/latest';

/// The same page as request target of the fallback: it answers with a
/// redirect whose `Location` ends in the newest release tag.
final Uri latestReleaseUri = Uri.parse(releasesUrl);

/// Each request (connect + response) must finish within this time.
const Duration updateTimeout = Duration(seconds: 10);

/// Both requests together; after this the button is free again in any case.
const Duration updateTotalTimeout = Duration(seconds: 15);

/// Larger responses are dropped (protects memory against a broken or hostile
/// answer). 100 tags are about 35 KB.
const int maxResponseBytes = 64 * 1024;

/// Minimum time between two automatic checks.
const Duration autoCheckInterval = Duration(hours: 24);

/// Only plain release tags count; pre-releases (`v1.0.0-rc1`), other tags and
/// anything with extra characters are ignored.
final RegExp releaseTagPattern = RegExp(r'^v\d+\.\d+\.\d+$');

// ---------------------------------------------------------------------------
// Versions
// ---------------------------------------------------------------------------

/// A MAJOR.MINOR.PATCH version (semantic versioning without pre-release or
/// build parts, which the app never uses).
class SemVer implements Comparable<SemVer> {
  const SemVer(this.major, this.minor, this.patch);

  final int major;
  final int minor;
  final int patch;

  /// Parses `1.2.3` or `v1.2.3`; `null` for anything else. Each part must be
  /// at most 9 digits, so huge numbers can never overflow.
  static SemVer? tryParse(String text) {
    final m = RegExp(r'^v?(\d{1,9})\.(\d{1,9})\.(\d{1,9})$').firstMatch(text);
    if (m == null) return null;
    return SemVer(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

  @override
  int compareTo(SemVer other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  bool operator >(SemVer other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) => other is SemVer && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}

/// Newest release version in a GitHub tags response, `null` if there is
/// none or the body is not the expected JSON. Never throws.
///
/// Expected shape: a JSON list of objects with a string `name`. Everything
/// else (other types, missing names, names not matching
/// [releaseTagPattern]) is skipped.
SemVer? newestReleaseTag(String body) {
  Object? json;
  try {
    json = jsonDecode(body);
  } on FormatException {
    return null;
  }
  if (json is! List) return null;
  SemVer? best;
  for (final item in json) {
    if (item is! Map) continue;
    final name = item['name'];
    if (name is! String || !releaseTagPattern.hasMatch(name)) continue;
    final v = SemVer.tryParse(name);
    if (v != null && (best == null || v > best)) best = v;
  }
  return best;
}

final RegExp _releaseLocationPattern = RegExp(
  r'^https://github\.com/c4ssiopeia/tortotrack/releases/tag/'
  r'(v\d+\.\d+\.\d+)$',
);

/// Version named by the `Location` header of [latestReleaseUri]; `null`
/// unless it is exactly the page of a plain release tag of this repository.
SemVer? releaseFromLocation(String? location) {
  final m = _releaseLocationPattern.firstMatch(location ?? '');
  return m == null ? null : SemVer.tryParse(m.group(1)!);
}

// ---------------------------------------------------------------------------
// Failures
// ---------------------------------------------------------------------------

/// Why a check gave no answer. About shows one sentence per value.
enum UpdateFailure {
  noConnection,
  timeout,

  /// GitHub's hourly request limit. It counts per internet address, which
  /// many phones share in a mobile network.
  rateLimit,

  /// TLS handshake or certificate problem (often a wrong device clock).
  secureConnection,

  /// Any other HTTP status than the expected one.
  httpStatus,

  /// Answered, but not with what GitHub normally sends.
  unexpectedAnswer,
}

/// GitHub answered with an unexpected HTTP status.
class UpdateHttpStatusException implements Exception {
  const UpdateHttpStatusException(this.statusCode, {this.rateLimited = false});

  final int statusCode;

  /// 403/429 whose headers say that the request limit is used up.
  final bool rateLimited;

  @override
  String toString() => 'HTTP $statusCode';
}

/// Reason and short technical code (for bug reports) for an error thrown by
/// one of the requests. The code never contains addresses or device data.
({UpdateFailure failure, String code}) describeUpdateError(Object error) {
  const timeout = (failure: UpdateFailure.timeout, code: 'Timeout');
  switch (error) {
    case TimeoutException():
      return timeout;
    case UpdateHttpStatusException(:final statusCode, :final rateLimited):
      return (
        failure: rateLimited
            ? UpdateFailure.rateLimit
            : UpdateFailure.httpStatus,
        code: 'HTTP $statusCode',
      );
    case TlsException(:final message, :final osError):
      // BoringSSL reports e.g. "CERTIFICATE_VERIFY_FAILED: certificate has
      // expired(handshake.cc:298)"; the middle part is the useful one.
      final detail = RegExp(
        r'CERTIFICATE_VERIFY_FAILED: ([a-zA-Z ]{1,60})',
      ).firstMatch('$message ${osError?.message}');
      return (
        failure: UpdateFailure.secureConnection,
        code: detail == null ? 'TLS' : 'TLS: ${detail.group(1)!.trim()}',
      );
    case SocketException(:final message, :final osError):
      // HttpClient.connectionTimeout and the system's own connect timeout
      // both arrive as SocketException.
      // The system's text can be translated, its number (ETIMEDOUT) cannot.
      if (osError?.errorCode == 110 ||
          '$message ${osError?.message}'.contains('timed out')) {
        return timeout;
      }
      final kind = message.contains('host lookup') ? 'DNS' : 'Network';
      return (
        failure: UpdateFailure.noConnection,
        code: osError == null ? kind : '$kind ${osError.errorCode}',
      );
    case HttpException(:final message)
        when message.startsWith('Connection closed'):
      // Dropped before or while answering, e.g. by a filter on the way.
      return (failure: UpdateFailure.noConnection, code: 'Closed');
    default:
      return (failure: UpdateFailure.unexpectedAnswer, code: 'Answer');
  }
}

// ---------------------------------------------------------------------------
// Network
// ---------------------------------------------------------------------------

/// Loads the tags response body. Throws on any problem; the caller turns
/// that into "unknown". Replaced by a fake in tests, so tests never touch
/// the network.
typedef TagFetcher = Future<String> Function();

/// Loads the newest version from the release page (fallback). Throws on any
/// problem. Replaced by a fake in tests.
typedef ReleaseFetcher = Future<SemVer> Function();

/// Real fetcher: one GET to [uri] (default [updateTagsUri]) with dart:io's
/// HttpClient (no extra dependency).
///
/// - Only two headers are set: `Accept` and `User-Agent`. Dart's own
///   User-Agent is switched off and its automatic `Accept-Encoding` header
///   removed (`autoUncompress = false`: the body is read as sent).
/// - No redirects are followed: a moved API answers 3xx, which counts as
///   "unknown" instead of silently going somewhere else.
/// - [timeout] covers the whole exchange; bodies above [maxBytes] are cut.
Future<String> fetchTagsBody({
  Uri? uri,
  Duration timeout = updateTimeout,
  int maxBytes = maxResponseBytes,
}) => _get(uri ?? updateTagsUri, timeout, (response) async {
  if (response.statusCode != HttpStatus.ok) throw _statusError(response);
  if (response.contentLength > maxBytes) {
    throw const HttpException('response too large');
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response) {
    bytes.add(chunk);
    if (bytes.length > maxBytes) {
      throw const HttpException('response too large');
    }
  }
  return utf8.decode(bytes.takeBytes());
});

/// Real fallback: one GET to [uri] (default [latestReleaseUri]) with the same
/// headers and [timeout]. Only the redirect target is read; it is checked by
/// [releaseFromLocation] and never requested, and the body is not read.
Future<SemVer> fetchLatestRelease({
  Uri? uri,
  Duration timeout = updateTimeout,
}) => _get(uri ?? latestReleaseUri, timeout, (response) async {
  if (response.statusCode < 300 || response.statusCode > 399) {
    throw _statusError(response);
  }
  final version = releaseFromLocation(
    response.headers.value(HttpHeaders.locationHeader),
  );
  if (version == null) throw const FormatException('unexpected redirect');
  return version;
});

/// Sends the GET and hands the response to [read]. Closing the client by
/// force at the end also drops whatever [read] left unread.
Future<T> _get<T>(
  Uri uri,
  Duration timeout,
  Future<T> Function(HttpClientResponse) read,
) async {
  final client = HttpClient()
    ..connectionTimeout = timeout
    ..userAgent = null
    ..autoUncompress = false;
  Future<T> exchange() async {
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    // dart:io adds `Accept-Encoding: gzip` on its own; drop it so exactly
    // the two headers below (plus the mandatory Host) are sent.
    request.headers
      ..removeAll(HttpHeaders.acceptEncodingHeader)
      ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
      ..set(HttpHeaders.userAgentHeader, 'tortotrack');
    return read(await request.close());
  }

  try {
    return await exchange().timeout(timeout);
  } finally {
    client.close(force: true);
  }
}

UpdateHttpStatusException _statusError(HttpClientResponse response) {
  final status = response.statusCode;
  final headers = response.headers;
  return UpdateHttpStatusException(
    status,
    rateLimited:
        (status == HttpStatus.forbidden ||
            status == HttpStatus.tooManyRequests) &&
        (headers['x-ratelimit-remaining']?.first == '0' ||
            headers[HttpHeaders.retryAfterHeader] != null),
  );
}

// ---------------------------------------------------------------------------
// Check + throttle + setting
// ---------------------------------------------------------------------------

/// Outcome of a check, as shown on the About page.
enum UpdateStatus { upToDate, available, unknown }

class UpdateResult {
  const UpdateResult(this.status, [this.latest])
    : failure = null,
      code = null,
      unreachable = false;

  const UpdateResult.unknown([
    this.failure,
    this.code,
    this.unreachable = false,
  ]) : status = UpdateStatus.unknown,
       latest = null;

  final UpdateStatus status;

  /// Newest version on GitHub; set when [status] is not unknown.
  final SemVer? latest;

  /// Why [status] is unknown, and the short technical code for it.
  final UpdateFailure? failure;
  final String? code;

  /// Every request failed to connect, so the app seems to have no internet at
  /// all. [failure] alone cannot tell: it names only the first request.
  final bool unreachable;
}

/// Runs update checks and keeps their small state in SharedPreferences:
/// the setting, the time of the last automatic check, the newest version
/// seen and the version whose banner the user dismissed. Nothing of this is
/// personal data.
class UpdateChecker {
  UpdateChecker({
    required this.currentVersion,
    TagFetcher? fetch,
    ReleaseFetcher? fetchRelease,
    Duration totalTimeout = updateTotalTimeout,
    DateTime Function()? clock,
  }) : _fetch = fetch ?? fetchTagsBody,
       // With an injected [fetch] there is no fallback unless it is injected
       // as well, so a test can never reach the network by accident.
       _fetchRelease =
           fetchRelease ?? (fetch == null ? fetchLatestRelease : null),
       _totalTimeout = totalTimeout,
       _clock = clock ?? DateTime.now;

  /// Version of the running app (`appVersion`).
  final String currentVersion;
  final TagFetcher _fetch;
  final ReleaseFetcher? _fetchRelease;

  /// The fallback in use, so a test can check that the app has the real one.
  @visibleForTesting
  ReleaseFetcher? get releaseFetcher => _fetchRelease;

  final Duration _totalTimeout;
  final DateTime Function() _clock;

  static const keyAutoCheck = 'update.autoCheck';
  static const keyLastCheckMs = 'update.lastCheckMs';
  static const keyLatest = 'update.latest';
  static const keyDismissed = 'update.dismissed';

  /// Off by default (owner decision E25, changed): the app makes no network
  /// request unless the user switches this on or taps "Check for updates".
  /// Installs that never touched the switch have no stored value, so they
  /// count as off too.
  static const bool autoCheckDefault = false;

  Future<bool> autoCheckEnabled() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getBool(keyAutoCheck) ?? autoCheckDefault;
    } on Object {
      // Unreadable store or a wrongly typed value: fall back to the default.
      return autoCheckDefault;
    }
  }

  Future<void> setAutoCheck(bool on) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(keyAutoCheck, on);
  }

  /// Asks GitHub now (About button). Remembers the newest version so the
  /// Today banner can use it without another request.
  ///
  /// If the API request fails, the release page is asked once. If that fails
  /// too, the first reason is reported. Never throws, and the requests never
  /// take longer than the overall limit.
  Future<UpdateResult> checkNow() async {
    final current = SemVer.tryParse(currentVersion);
    if (current == null) return const UpdateResult.unknown();
    ({UpdateFailure failure, String code})? problem;
    var unreachable = true;

    void failed(Object error) {
      final p = describeUpdateError(error);
      problem ??= p;
      unreachable &= p.failure == UpdateFailure.noConnection;
    }

    Future<SemVer?> ask() async {
      try {
        final latest = newestReleaseTag(await _fetch());
        if (latest != null) return latest;
        throw const FormatException('no release tag');
      } on Object catch (e) {
        failed(e);
      }
      return _fetchRelease?.call();
    }

    SemVer? latest;
    try {
      latest = await ask().timeout(_totalTimeout);
    } on Object catch (e) {
      failed(e);
    }
    if (latest == null) {
      return UpdateResult.unknown(
        problem?.failure,
        problem?.code,
        unreachable,
      );
    }
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(keyLatest, latest.toString());
    } on Object {
      // Not remembering is harmless; the result is still shown.
    }
    return UpdateResult(
      latest > current ? UpdateStatus.available : UpdateStatus.upToDate,
      latest,
    );
  }

  /// Automatic check on app start. Returns the version to announce on Today,
  /// or `null` (setting off, nothing newer, dismissed, or unknown).
  ///
  /// Sends a request only when the setting is on and the last automatic
  /// check is 24 h or more ago (or lies in the future: the clock was set
  /// back). The time is stored BEFORE the request, so a failing network is
  /// not asked again on every start. Within the 24 h the newest version seen
  /// earlier is used, so the banner stays until it is dismissed.
  Future<SemVer?> autoCheck() async {
    try {
      if (!await autoCheckEnabled()) return null;
      final p = await SharedPreferences.getInstance();
      final now = _clock().millisecondsSinceEpoch;
      final last = p.getInt(keyLastCheckMs);
      final elapsed = last == null ? null : now - last;
      if (elapsed == null ||
          elapsed < 0 ||
          elapsed >= autoCheckInterval.inMilliseconds) {
        await p.setInt(keyLastCheckMs, now);
        await checkNow();
      }
      return await pendingUpdate();
    } on Object {
      // Never let the convenience check break the start of the app.
      return null;
    }
  }

  /// Newest version seen that is newer than the app and not dismissed.
  Future<SemVer?> pendingUpdate() async {
    final current = SemVer.tryParse(currentVersion);
    if (current == null) return null;
    final p = await SharedPreferences.getInstance();
    final latest = SemVer.tryParse(p.getString(keyLatest) ?? '');
    if (latest == null || !(latest > current)) return null;
    if (p.getString(keyDismissed) == latest.toString()) return null;
    return latest;
  }

  /// Hides the Today banner for [version]; a later version shows it again.
  Future<void> dismiss(SemVer version) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(keyDismissed, version.toString());
  }
}

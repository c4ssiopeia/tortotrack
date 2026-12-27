// Update check (decision E25): asks GitHub whether a newer tortotrack
// version exists. The owner asked for it; it is opt-out (setting on About).
//
// What is sent: one GET to the public GitHub tags API of the repository,
// with only the headers `Accept` and `User-Agent: tortotrack`. Nothing about
// the user, the device or the data is sent; no cookie, no token, no app
// version (the comparison happens on the phone).
//
// Versions are the repository's git tags vX.Y.Z; the APKs are attached to
// the GitHub Release of each tag.
//
// Every failure (no network, timeout, HTTP error, too big, bad JSON) ends
// as a silent "unknown": the check is a convenience and must never disturb
// the app.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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

/// Whole request (connect + response) must finish within this time.
const Duration updateTimeout = Duration(seconds: 10);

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

// ---------------------------------------------------------------------------
// Network
// ---------------------------------------------------------------------------

/// Loads the tags response body. Throws on any problem; the caller turns
/// that into "unknown". Replaced by a fake in tests, so tests never touch
/// the network.
typedef TagFetcher = Future<String> Function();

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
}) async {
  final client = HttpClient()
    ..connectionTimeout = timeout
    ..userAgent = null
    ..autoUncompress = false;
  try {
    return await _get(client, uri ?? updateTagsUri, maxBytes).timeout(timeout);
  } finally {
    client.close(force: true);
  }
}

Future<String> _get(HttpClient client, Uri uri, int maxBytes) async {
  final request = await client.getUrl(uri);
  request.followRedirects = false;
  // dart:io adds `Accept-Encoding: gzip` on its own; drop it so exactly
  // the two headers below (plus the mandatory Host) are sent.
  request.headers
    ..removeAll(HttpHeaders.acceptEncodingHeader)
    ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
    ..set(HttpHeaders.userAgentHeader, 'tortotrack');
  final response = await request.close();
  if (response.statusCode != HttpStatus.ok) {
    // Drain so the connection is released, then report the failure.
    unawaited(response.drain<void>().catchError((_) {}));
    throw HttpException('HTTP ${response.statusCode}', uri: uri);
  }
  if (response.contentLength > maxBytes) {
    unawaited(response.drain<void>().catchError((_) {}));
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
}

// ---------------------------------------------------------------------------
// Check + throttle + setting
// ---------------------------------------------------------------------------

/// Outcome of a check, as shown on the About page.
enum UpdateStatus { upToDate, available, unknown }

class UpdateResult {
  const UpdateResult(this.status, [this.latest]);

  const UpdateResult.unknown() : this(UpdateStatus.unknown);

  final UpdateStatus status;

  /// Newest version on GitHub; set when [status] is not unknown.
  final SemVer? latest;
}

/// Runs update checks and keeps their small state in SharedPreferences:
/// the setting, the time of the last automatic check, the newest version
/// seen and the version whose banner the user dismissed. Nothing of this is
/// personal data.
class UpdateChecker {
  UpdateChecker({
    required this.currentVersion,
    TagFetcher? fetch,
    DateTime Function()? clock,
  }) : _fetch = fetch ?? fetchTagsBody,
       _clock = clock ?? DateTime.now;

  /// Version of the running app (`appVersion`).
  final String currentVersion;
  final TagFetcher _fetch;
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
  Future<UpdateResult> checkNow() async {
    final current = SemVer.tryParse(currentVersion);
    if (current == null) return const UpdateResult.unknown();
    SemVer? latest;
    try {
      latest = newestReleaseTag(await _fetch());
    } on Object {
      // Network, timeout, size cap, encoding: all just "couldn't check".
      return const UpdateResult.unknown();
    }
    if (latest == null) return const UpdateResult.unknown();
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

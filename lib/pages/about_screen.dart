import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../src/network_settings.dart' as network_settings;
import '../src/theme.dart';
import '../src/update_check.dart';
import 'why_screen.dart';

// "About this app": honest authorship, version, licence, source link and
// the privacy promise. Same look as the
// other info pages (cards and texts per docs/v0.6/mockup/Settings.dc.html).

/// App version shown on this page and on the licences page.
///
/// Single place for the version string in the UI. It must match the
/// `version:` line in pubspec.yaml (without the `+build` part) — update both
/// together when releasing. Hard-coded instead of read via a plugin such as
/// package_info_plus to avoid a new dependency for one string.
const String appVersion = '0.7.2';

/// Public source repository.
const String sourceUrl = 'https://github.com/c4ssiopeia/tortotrack';

/// Full licence text on the PolyForm website.
const String licenceUrl =
    'https://polyformproject.org/licenses/noncommercial/1.0.0';

const String authorshipText =
    'This app was written by Claude, the AI model by Anthropic, using '
    'Claude Code. The ideas, requirements and testing come from the project '
    'owner (GitHub: c4ssiopeia).';

/// Credit for the app logo (owner request).
const String logoCreditText = "Logo: CosmicMara (drawn by the app's owner)";

/// The one privacy promise of this page ("Your data" section). Worded with
/// "phone" like the rest of the app; the update note below only adds what
/// the optional check sends, so the promise is not repeated.
const String privacyText = 'Your data never leaves your phone.';

/// Privacy note under the update switch (E25, check optional and off by
/// default).
const String updatePrivacyText =
    'Optional: checks GitHub for a new version. No personal data is sent.';

/// Dialog after a failed "Check for updates" when the app has no internet at
/// all (Android only): some systems have a switch per app that blocks it.
const String networkDialogTitle = "tortotrack can't reach the internet";
const String networkDialogText =
    'Your phone may be blocking it for this app. If the settings show '
    '"Allow network access", turn it on. If you are offline, connect '
    'first.';

/// Shown if Android could open none of the settings pages.
const String settingsNotOpenedText =
    "Couldn't open the settings. Find tortotrack in your phone's settings.";

/// Result line of "Check for updates".
String updateResultText(UpdateResult r) => switch (r.status) {
  UpdateStatus.upToDate => 'Up to date: v$appVersion is the latest version.',
  UpdateStatus.available => 'tortotrack v${r.latest} is available.',
  UpdateStatus.unknown => switch (r.failure) {
    UpdateFailure.noConnection =>
      'No connection to GitHub. Check your internet and try again.',
    UpdateFailure.timeout =>
      'GitHub took too long to answer. Try again later.',
    UpdateFailure.rateLimit =>
      "GitHub's hourly limit is reached, so try again in an hour.",
    UpdateFailure.secureConnection =>
      "The secure connection to GitHub failed, so check your phone's date and "
          'time.',
    UpdateFailure.httpStatus =>
      'GitHub answered with an error. Try again later.',
    UpdateFailure.unexpectedAnswer =>
      'GitHub sent an unexpected answer. Try again later.',
    null => "Couldn't check. Try again later.",
  },
};

class AboutScreen extends StatefulWidget {
  const AboutScreen({
    super.key,
    this.updateChecker,
    this.openNetworkSettings = network_settings.openNetworkSettings,
  });

  /// `null` = the real checker (GitHub, only when the user presses the
  /// button). Tests inject one with a fake fetcher.
  final UpdateChecker? updateChecker;

  /// Opens the phone's network settings for this app; `false` = not possible.
  /// Injectable for tests.
  final Future<bool> Function() openNetworkSettings;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final UpdateChecker _checker =
      widget.updateChecker ?? UpdateChecker(currentVersion: appVersion);
  bool _autoCheck = UpdateChecker.autoCheckDefault;
  bool _checking = false;
  UpdateResult? _result;
  final _resultKey = GlobalKey();
  late final AppLifecycleListener _lifecycle;

  /// The settings were opened from the dialog: check once more on return.
  bool _checkOnReturn = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    _loadSetting();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _onResume() {
    if (!_checkOnReturn) return;
    _checkOnReturn = false;
    // Without the dialog: the user has just been to the settings, and the
    // reason is under the button anyway.
    if (!_checking) _runCheck();
  }

  Future<void> _loadSetting() async {
    final on = await _checker.autoCheckEnabled();
    if (mounted && on != _autoCheck) setState(() => _autoCheck = on);
  }

  Future<void> _setAutoCheck(bool on) async {
    setState(() => _autoCheck = on);
    try {
      await _checker.setAutoCheck(on);
    } on Object {
      // Not saved: show the stored state again.
      await _loadSetting();
    }
  }

  /// The button: checks, and explains a missing connection in a dialog.
  Future<void> _checkNow() async {
    final r = await _runCheck();
    if (mounted &&
        r.unreachable &&
        defaultTargetPlatform == TargetPlatform.android) {
      await _offerNetworkSettings();
    }
  }

  Future<void> _offerNetworkSettings() async {
    final c = TortoColors.of(context);
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        // Title and text scroll together with very large text.
        scrollable: true,
        // Narrower than the default 40, so that both buttons keep their text
        // on one line on a small phone with large text.
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        actionsOverflowButtonSpacing: 8,
        title: const Text(networkDialogTitle),
        content: const Text(networkDialogText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            key: const Key('networkDialogOpen'),
            style: FilledButton.styleFrom(
              backgroundColor: c.selection,
              foregroundColor: c.onSelection,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
              textStyle: const TextStyle(
                  fontFamily: TortoFonts.body,
                  fontSize: 15,
                  fontWeight: FontWeight.w600),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Open settings', textAlign: TextAlign.center),
          ),
        ],
      ),
    );
    if (open != true || !mounted) return;
    // Set before opening, so that a quick return cannot be missed.
    _checkOnReturn = true;
    if (await widget.openNetworkSettings()) return;
    _checkOnReturn = false;
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(const SnackBar(content: Text(settingsNotOpenedText)));
  }

  /// Runs one check and shows its result under the button.
  Future<UpdateResult> _runCheck() async {
    setState(() {
      _checking = true;
      _result = null;
    });
    final r = await _checker.checkNow();
    if (!mounted) return r;
    setState(() {
      _checking = false;
      _result = r;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealResult());
    return r;
  }

  /// Scrolls down just far enough to show the whole result above the system
  /// navigation bar; does nothing if it is visible already.
  ///
  /// Moves only this page: `Scrollable.ensureVisible` would also move the
  /// tab view around it and pull back a user who has switched tabs meanwhile.
  void _revealResult() {
    final target = _resultKey.currentContext;
    final box = target?.findRenderObject();
    if (target == null || box == null) return;
    final position = Scrollable.of(target).position;
    final needed =
        RenderAbstractViewport.of(box).getOffsetToReveal(box, 1).offset +
        MediaQuery.paddingOf(target).bottom;
    final offset = math.min(needed, position.maxScrollExtent);
    if (offset <= position.pixels) return;
    if (MediaQuery.disableAnimationsOf(target)) {
      position.jumpTo(offset);
    } else {
      position.animateTo(
        offset,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final body = TextStyle(fontSize: 16, height: 23 / 16, color: c.text);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SubPageHeader('About this app'),
          const SizedBox(height: 12),
          InfoCard(
            children: [
              _InfoRow(label: 'Version', value: appVersion),
              _InfoRow(
                label: 'Licence',
                value: 'PolyForm Noncommercial 1.0.0',
                url: licenceUrl,
              ),
              _InfoRow(
                label: 'Source code',
                value: 'c4ssiopeia/tortotrack',
                url: sourceUrl,
              ),
            ],
          ),
          const SizedBox(height: 20),
          _Heading('Who made it'),
          const SizedBox(height: 4),
          Text(authorshipText, style: body),
          const SizedBox(height: 6),
          Text(
            logoCreditText,
            style: TextStyle(fontSize: 14, height: 20 / 14, color: c.textMuted),
          ),
          const SizedBox(height: 20),
          _Heading('Your data'),
          const SizedBox(height: 4),
          Text(privacyText, style: body),
          const SizedBox(height: 20),
          _Heading('Updates'),
          const SizedBox(height: 8),
          _updatesCard(c),
          const SizedBox(height: 16),
          InfoCard(
            children: [
              NavRow(
                title: 'Licences',
                subtitle: 'Fonts and open-source packages',
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'tortotrack',
                  applicationVersion: appVersion,
                  // Full-screen above the tab shell, with its own back button.
                  useRootNavigator: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _updatesCard(TortoColors c) {
    final r = _result;
    return InfoCard(
      children: [
        MergeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Check automatically once a day',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                    ),
                  ),
                ),
                Switch(
                  key: const Key('updateAutoSwitch'),
                  value: _autoCheck,
                  onChanged: _setAutoCheck,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            updatePrivacyText,
            style: TextStyle(fontSize: 14, height: 20 / 14, color: c.textMuted),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton(
              key: const Key('updateCheckNow'),
              onPressed: _checking ? null : _checkNow,
              style: OutlinedButton.styleFrom(
                foregroundColor: c.text,
                disabledForegroundColor: c.textMuted,
                side: BorderSide(color: c.outline, width: 2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontFamily: TortoFonts.body,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(_checking ? 'Checking…' : 'Check for updates'),
            ),
          ),
        ),
        if (r != null)
          Padding(
            key: _resultKey,
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      updateResultText(r),
                      key: const Key('updateResult'),
                      style: TextStyle(
                        fontSize: 15,
                        height: 22 / 15,
                        color: c.text,
                      ),
                    ),
                  ),
                  if (r.code case final code?)
                    Text(
                      'Code: $code',
                      key: const Key('updateResultCode'),
                      style: TextStyle(
                        fontSize: 14,
                        height: 20 / 14,
                        color: c.textMuted,
                      ),
                    ),
                  if (r.status == UpdateStatus.available)
                    ExternalLink('Download', releasesUrl),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: TextStyle(
        fontFamily: TortoFonts.heading,
        fontWeight: FontWeight.w700,
        fontSize: 18,
        height: 1.3,
        color: TortoColors.of(context).text,
      ),
    ),
  );
}

/// Label left, value right; the value is a browser link when [url] is set.
class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.url});
  final String label;
  final String value;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 54),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: c.text,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: url == null
                  ? Text(
                      value,
                      style: TextStyle(fontSize: 15, color: c.textMuted),
                    )
                  : ExternalLink(value, url!, height: 22),
            ),
          ),
        ],
      ),
    );
  }
}

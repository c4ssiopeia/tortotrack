import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import '../database/database.dart';
import '../database/weight_entry.dart';
import '../src/csv_io.dart';
import '../src/tally_csv.dart';
import '../src/theme.dart';
import 'about_screen.dart';
import 'limits_screen.dart';
import 'why_screen.dart';

// Settings tab (v0.6 look: docs/v0.6/mockup/Settings.dc.html).
//
// The tab hosts its own nested Navigator so the sub-pages (Suggested limits,
// Why it works this way, About, Export) open INSIDE the tab: the app bar and
// the four tabs stay visible, exactly as in the mockups. The system back
// button is routed to the nested Navigator by [NavigatorPopHandler].

enum _ExportFormat { simple, fourmilab }

/// A CSV file ready to save or share.
typedef CsvFile = ({Uint8List bytes, String fileName});

/// Tally CSV for export: UTF-8 bytes of [buildTallyCsv] and the file name
/// `tortotrack-tallies-YYYY-MM-DD.csv` (date of [now]). Null when there are
/// no tallies, so the UI can say so instead of writing a header-only file.
CsvFile? tallyCsvFile(List<TallyCsvRow> rows, DateTime now) {
  if (rows.isEmpty) return null;
  return (
    bytes: Uint8List.fromList(utf8.encode(buildTallyCsv(rows))),
    fileName: 'tortotrack-tallies-${DateFormat('yyyy-MM-dd').format(now)}.csv',
  );
}

/// Text of the "Delete all data" confirmation. Lists everything that
/// AppDatabase.deleteAllData wipes (Lastenheft: also tallies, categories and
/// energy inputs).
const deleteAllMessage =
    'This permanently deletes all weights, tallies, categories and energy '
    'inputs (age, energy use) on this device. The three standard categories '
    'come back with their default limits. This cannot be undone.';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.deleteAllData, this.navigatorKey});

  /// "Delete all data" action; defaults to `db.deleteAllData`. Injectable for
  /// widget tests (the real database is not available there).
  final Future<void> Function()? deleteAllData;

  /// Key of the tab's nested Navigator. The app shell passes its own key so
  /// it can pop the tab back to its root page when the user leaves the tab or
  /// re-taps it; `null` = a private key (standalone use, e.g. tests).
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _ownNavKey = GlobalKey<NavigatorState>();
  GlobalKey<NavigatorState> get _navKey => widget.navigatorKey ?? _ownNavKey;

  @override
  Widget build(BuildContext context) {
    return NavigatorPopHandler<Object?>(
      onPopWithResult: (_) => _navKey.currentState?.maybePop(),
      child: Navigator(
        key: _navKey,
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _SettingsHome(deleteAllData: widget.deleteAllData),
        ),
      ),
    );
  }
}

/// Opens a sub-page inside the Settings tab. The page gets its own
/// background-coloured [Material] so route transitions do not show through.
Future<void> _openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) =>
            Material(color: TortoColors.of(ctx).background, child: page),
      ),
    );

class _SettingsHome extends StatelessWidget {
  const _SettingsHome({this.deleteAllData});
  final Future<void> Function()? deleteAllData;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return Material(
      color: c.background,
      child: ListView(
        // Mockup: padding 18 20, 12 px gap between blocks.
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        children: [
          const PageHeading('Settings', fontSize: 22, height: 28),
          const SizedBox(height: 12),
          InfoCard(
            children: [
              NavRow(
                title: 'Suggested limits',
                subtitle: 'Work out a starting point',
                onTap: () => _openPage(context, const LimitsScreen()),
              ),
              NavRow(
                title: 'Why it works this way',
                subtitle: 'Method, studies and sources',
                onTap: () => _openPage(context, const WhyScreen()),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _SectionTitle('App'),
          const SizedBox(height: 12),
          InfoCard(
            children: [
              ValueListenableBuilder<WeightGoal>(
                valueListenable: goalNotifier,
                builder: (ctx, goal, _) => NavRow(
                  title: 'Goal',
                  value: _goalLabel(goal),
                  onTap: () => _pick<WeightGoal>(
                    ctx,
                    title: 'Goal',
                    current: goal,
                    options: {
                      for (final g in WeightGoal.values) g: _goalLabel(g),
                    },
                    onPicked: setGoal,
                  ),
                ),
              ),
              ValueListenableBuilder<ThemeMode>(
                valueListenable: themeNotifier,
                builder: (ctx, mode, _) => NavRow(
                  title: 'Appearance',
                  value: _themeLabel(mode),
                  onTap: () => _pick<ThemeMode>(
                    ctx,
                    title: 'Appearance',
                    current: mode,
                    options: {
                      for (final m in const [
                        ThemeMode.light,
                        ThemeMode.dark,
                        ThemeMode.system,
                      ])
                        m: _themeLabel(m),
                    },
                    onPicked: _setTheme,
                  ),
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: useLbsNotifier,
                builder: (ctx, useLbs, _) => NavRow(
                  title: 'Units',
                  value: useLbs ? 'lbs' : 'kg',
                  onTap: () => _pick<bool>(
                    ctx,
                    title: 'Units',
                    current: useLbs,
                    options: const {
                      false: 'kg',
                      true: 'lbs (weight is always stored in kg)',
                    },
                    onPicked: _setUseLbs,
                  ),
                ),
              ),
              ValueListenableBuilder<DecimalSeparator>(
                valueListenable: decimalSeparatorNotifier,
                builder: (ctx, sep, _) => NavRow(
                  title: 'Decimal separator',
                  value: _separatorLabel(sep),
                  onTap: () => _pick<DecimalSeparator>(
                    ctx,
                    title: 'Decimal separator',
                    current: sep,
                    options: const {
                      DecimalSeparator.dot: 'Dot (90.00 kg)',
                      DecimalSeparator.comma: 'Comma (90,00 kg)',
                    },
                    onPicked: _setDecimalSeparator,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _SectionTitle('Your data'),
          const SizedBox(height: 12),
          InfoCard(
            children: [
              NavRow(
                title: 'Export, share, import',
                value: 'CSV',
                onTap: () => _openPage(context, const _ExportPage()),
              ),
              NavRow(
                title: 'Delete all data',
                titleColor: c.link,
                onTap: () => _confirmDeleteAll(context),
              ),
            ],
          ),
          const SizedBox(height: 12),
          InfoCard(
            children: [
              NavRow(
                title: 'About this app',
                subtitle: 'Version $appVersion, licence, source',
                onTap: () => _openPage(context, const AboutScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAll(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete all data?'),
        content: const Text(deleteAllMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Delete all',
              style: TextStyle(color: TortoColors.of(ctx).link),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await (deleteAllData ?? db.deleteAllData)();
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('All data deleted.')));
    }
  }
}

String _goalLabel(WeightGoal g) => switch (g) {
  WeightGoal.lose => 'Lose',
  WeightGoal.maintain => 'Maintain',
  WeightGoal.gain => 'Gain',
};

String _themeLabel(ThemeMode m) => switch (m) {
  ThemeMode.light => 'Light',
  ThemeMode.dark => 'Dark',
  ThemeMode.system => 'System',
};

String _separatorLabel(DecimalSeparator s) =>
    s == DecimalSeparator.dot ? 'Dot' : 'Comma';

/// Stores the goal. Settings is the only place that sets it; it never changes
/// the limits of a category by itself.
Future<void> setGoal(WeightGoal goal) async {
  goalNotifier.value = goal;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('goal', goal.name);
}

Future<void> _setTheme(ThemeMode mode) async {
  themeNotifier.value = mode;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('theme', _themeLabel(mode).toLowerCase());
}

Future<void> _setUseLbs(bool value) async {
  useLbsNotifier.value = value;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('useLbs', value);
}

Future<void> _setDecimalSeparator(DecimalSeparator separator) async {
  decimalSeparatorNotifier.value = separator;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('decimalSeparator', separator.name);
}

/// Small choice dialog for the "App" rows; the current value is checked.
Future<void> _pick<T>(
  BuildContext context, {
  required String title,
  required T current,
  required Map<T, String> options,
  required Future<void> Function(T) onPicked,
}) async {
  final picked = await showDialog<T>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(title),
      children: [
        for (final MapEntry(key: value, value: label) in options.entries)
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(value),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: value == current
                      ? const Icon(Icons.check, size: 20)
                      : null,
                ),
                Expanded(child: Text(label)),
              ],
            ),
          ),
      ],
    ),
  );
  if (picked != null && picked != current) await onPicked(picked);
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      // Mockup h2: Bricolage Grotesque 700, 17 px.
      style: TextStyle(
        fontFamily: TortoFonts.heading,
        fontWeight: FontWeight.w700,
        fontSize: 17,
        color: TortoColors.of(context).text,
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Export, share, import (unchanged behaviour from v0.5.4, new look)
// ---------------------------------------------------------------------------

class _ExportPage extends StatefulWidget {
  const _ExportPage();

  @override
  State<_ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<_ExportPage> {
  _ExportFormat _exportFormat = _ExportFormat.simple;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('exportFormat');
    if (saved == 'fourmilab' && mounted) {
      setState(() => _exportFormat = _ExportFormat.fourmilab);
    }
  }

  Future<void> _setExportFormat(_ExportFormat fmt) async {
    setState(() => _exportFormat = fmt);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('exportFormat', fmt.name);
  }

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      children: [
        const SubPageHeader('Export, share, import'),
        // Same rhythm as the Settings home: 12 px, section title, 12 px, card.
        const SizedBox(height: 12),
        const _SectionTitle('Weights'),
        const SizedBox(height: 12),
        InfoCard(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              // Wrap: with a large font the buttons move below the label.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    'Format',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                    ),
                  ),
                  SegmentedButton<_ExportFormat>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: _ExportFormat.simple,
                        label: Text('Simple'),
                      ),
                      ButtonSegment(
                        value: _ExportFormat.fourmilab,
                        label: Text('Fourmilab'),
                      ),
                    ],
                    selected: {_exportFormat},
                    onSelectionChanged: (s) => _setExportFormat(s.first),
                  ),
                ],
              ),
            ),
            NavRow(
              title: 'Export as CSV',
              subtitle: _exportFormat == _ExportFormat.simple
                  ? 'Date and weight in kg. Choose a local folder.'
                  : "Fourmilab Hacker's Diet format. Choose a local folder.",
              onTap: () => _exportCsv(context),
            ),
            NavRow(
              title: 'Share CSV',
              subtitle: 'Send to another app — Nextcloud, email, etc.',
              onTap: () => _shareCsv(context),
            ),
            NavRow(
              title: 'Import from CSV',
              subtitle: 'Detects simple or Fourmilab format',
              onTap: () => _importCsv(context),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const _SectionTitle('Tallies'),
        const SizedBox(height: 12),
        // Tallies are a separate file (Lastenheft: "Striche als eigene CSV");
        // the weight CSV above is unchanged. Energy inputs are never exported.
        InfoCard(
          children: [
            NavRow(
              title: 'Export tallies as CSV',
              subtitle: 'Date, category, unit, limit, count and kind.',
              onTap: () => _exportTallies(context, share: false),
            ),
            NavRow(
              title: 'Share tallies CSV',
              subtitle: 'Send to another app — Nextcloud, email, etc.',
              onTap: () => _exportTallies(context, share: true),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _exportTallies(
    BuildContext context, {
    required bool share,
  }) async {
    final file = tallyCsvFile(await db.getTallyCsvRows(), DateTime.now());
    if (!context.mounted) return;
    if (file == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No tallies to export.')));
      return;
    }
    if (share) {
      await _shareFile(file);
    } else {
      await _saveFile(context, file, 'Export tallies as CSV');
    }
  }

  // Builds the CSV bytes + filename for the currently selected export
  // format, or null (after showing a snackbar) if there's nothing to export.
  Future<CsvFile?> _prepareExport(BuildContext context) async {
    final entries = await db.getAllEntries();
    if (entries.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('No data to export.')));
      }
      return null;
    }

    final csv = _exportFormat == _ExportFormat.simple
        ? buildSimpleCsv(entries)
        : buildFourmilabCsv(entries);
    final bytes = Uint8List.fromList(utf8.encode(csv));

    final formatTag = _exportFormat == _ExportFormat.simple
        ? 'simple'
        : 'fourmilab';
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final fileName = 'tortotrack_${formatTag}_$timestamp.csv';
    return (bytes: bytes, fileName: fileName);
  }

  Future<void> _exportCsv(BuildContext context) async {
    final prepared = await _prepareExport(context);
    if (prepared == null || !context.mounted) return;
    await _saveFile(context, prepared, 'Export weight data as CSV');
  }

  Future<void> _shareCsv(BuildContext context) async {
    final prepared = await _prepareExport(context);
    if (prepared == null) return;
    await _shareFile(prepared);
  }

  /// "Save As" via the system file dialog.
  Future<void> _saveFile(
    BuildContext context,
    CsvFile file,
    String dialogTitle,
  ) async {
    final (:bytes, :fileName) = file;
    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: ['csv'],
      bytes: bytes,
    );

    if (outputPath == null) return; // user cancelled the dialog

    // On Android/iOS the plugin writes the file itself from `bytes` via the
    // system's Storage Access Framework. On desktop it only returns the
    // chosen path and leaves writing the file to us.
    if (!Platform.isAndroid && !Platform.isIOS) {
      await File(outputPath).writeAsBytes(bytes);
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved to $outputPath'),
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  // Hands the CSV to another app (Nextcloud, email, etc.) via the OS share
  // sheet instead of the SAF "Save As" dialog. This matters specifically for
  // cloud-backed destinations: file_picker's saveFile() writes bytes
  // synchronously on the UI thread, which is unreliable once the other end
  // of that write is a network upload (Android can cut it short, leaving an
  // empty file, with no error). Sharing hands the file to the receiving app
  // instead, which uploads it on its own terms — the standard Android way
  // to pass a file to another app.
  Future<void> _shareFile(CsvFile file) async {
    final (:bytes, :fileName) = file;
    final tempDir = await getTemporaryDirectory();
    final tmp = File(p.join(tempDir.path, fileName));
    await tmp.writeAsBytes(bytes);

    await SharePlus.instance.share(
      ShareParams(files: [XFile(tmp.path, mimeType: 'text/csv')]),
    );
  }

  Future<void> _importCsv(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
      dialogTitle: 'Import weight data (simple or Fourmilab format)',
    );

    if (result == null || result.files.single.path == null) return;

    // Rejects oversized/garbage files (CsvImportException) and non-UTF-8
    // binaries (FormatException) with a message instead of crashing.
    final List<WeightEntry> entries;
    try {
      final file = File(result.files.single.path!);
      if (await file.length() > maxImportChars) {
        throw const CsvImportException('File is too large.');
      }
      entries = parseCsv(await file.readAsString());
    } on Exception catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is CsvImportException ? e.message : 'Could not read the file.',
            ),
          ),
        );
      }
      return;
    }

    if (entries.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No valid entries found in the file.')),
        );
      }
      return;
    }

    // One transaction, one refresh of the screens (see upsertEntries).
    await db.upsertEntries(entries);

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Imported ${entries.length} entries.'),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }
}

import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'src/demo_data.dart';
import 'src/demo_prefs.dart';
import 'src/limits.dart' show WeightGoal;
import 'src/logical_day.dart';
import 'src/theme.dart';
import 'src/update_check.dart';
import 'widgets/nav_icons.dart';
import 'pages/today_screen.dart';
import 'pages/limits_screen.dart' show openSuggestedLimits;
import 'pages/table_screen.dart';
import 'pages/graph_screen.dart';
import 'pages/settings_screen.dart';
import 'pages/about_screen.dart' show appVersion;
import 'database/database.dart';

export 'src/limits.dart' show WeightGoal;


// Display-only: which character separates the whole and fractional part of
// a number on screen. CSV export always uses '.' regardless of this setting.
enum DecimalSeparator { dot, comma }

// Global notifiers so any widget can read or change app-wide preferences
// without needing to pass callbacks all the way down the widget tree.
final themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.system);
// true = display weights in lbs; false = kg (storage is always kg).
final useLbsNotifier = ValueNotifier<bool>(false);
// Lose/Maintain/Gain, set only in Settings. Drives the trend coloring and
// which kcal target the Suggested limits page works out.
final goalNotifier = ValueNotifier<WeightGoal>(WeightGoal.lose);
// Decimal separator used when displaying numbers: '90.00' vs '90,00'.
final decimalSeparatorNotifier =
    ValueNotifier<DecimalSeparator>(DecimalSeparator.dot);
// Shared month shown in both table and graph — keeps them in sync across tabs.
final monthNotifier = ValueNotifier<DateTime>(_startMonth());

// Month of the logical today (00:00–02:59 on the 1st still shows the
// previous month, see lib/src/logical_day.dart).
DateTime _startMonth() {
  final d = logicalToday(DateTime.now());
  return DateTime(d.year, d.month);
}

void main() {
  runZonedGuarded(_startup, _showCrashScreen);
}

Future<void> _startup() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.dumpErrorToConsole(details);
    _showCrashScreen(details.exception, details.stack ?? StackTrace.empty);
  };

  // On desktop platforms (Linux, Windows, macOS) sqflite needs the FFI
  // backend because there is no platform channel to the OS's built-in SQLite.
  // sqfliteFfiInit() loads the system libsqlite3 and sets databaseFactory to
  // databaseFactoryFfi so that all subsequent openDatabase() calls go through FFI.
  if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // One-shot migration: move the database from the old NativeDatabase path
  // (getApplicationSupportDirectory) to the new sqflite path (getDatabasesPath).
  // Silent — a fresh empty database is created if anything goes wrong.
  //
  // A demo build leaves everything of the normal app alone: no migration, and
  // its own settings file (lib/src/demo_prefs.dart), because "Delete all data"
  // and "Use these limits" also change settings.
  if (seedDemoData) {
    await useDemoPrefs();
  } else {
    await _migrateLegacyDatabase();
  }

  final prefs = await SharedPreferences.getInstance();
  themeNotifier.value =
      parseThemePref(prefs.getString('theme'), prefs.getBool('darkMode'));
  goalNotifier.value = switch (prefs.getString('goal') ?? 'lose') {
    'maintain' => WeightGoal.maintain,
    'gain' => WeightGoal.gain,
    _ => WeightGoal.lose,
  };
  useLbsNotifier.value = prefs.getBool('useLbs') ?? false;
  decimalSeparatorNotifier.value =
      switch (prefs.getString('decimalSeparator') ?? 'dot') {
    'comma' => DecimalSeparator.comma,
    _ => DecimalSeparator.dot,
  };
  _registerFontLicenses();
  if (seedDemoData) await db.seedDummyData();
  runApp(const MainApp());
}

/// Maps the stored theme preference to a [ThemeMode].
///
/// [theme] is the 'theme' key ('light' / 'dark' / 'system'). Builds before
/// v0.5.0 stored a 'darkMode' bool instead ([legacyDark]); it is only used
/// when no 'theme' key exists. Unknown values fall back to system.
ThemeMode parseThemePref(String? theme, bool? legacyDark) {
  final value = theme ?? (legacyDark == true ? 'dark' : 'system');
  return switch (value) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

// The bundled fonts are SIL OFL 1.1, whose licence must ship with them.
// Adding the texts to Flutter's LicenseRegistry lists them on the standard
// licences page (showLicensePage / AboutListTile).
void _registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    const fonts = [
      ('Figtree', 'assets/fonts/Figtree-OFL.txt'),
      ('Bricolage Grotesque', 'assets/fonts/BricolageGrotesque-OFL.txt'),
    ];
    for (final (family, file) in fonts) {
      yield LicenseEntryWithLineBreaks(
          [family], await rootBundle.loadString(file));
    }
  });
}

// Moves the database from the old NativeDatabase directory to the sqflite
// directory so data is not lost when upgrading from the previous build.
Future<void> _migrateLegacyDatabase() async {
  try {
    final appDir = await getApplicationSupportDirectory();
    final oldFile = File(p.join(appDir.path, 'tortotrack.db'));
    if (!oldFile.existsSync()) return;

    final newDir = await sqflite.getDatabasesPath();
    final newFile = File(p.join(newDir, 'tortotrack.db'));
    if (newFile.existsSync()) return; // already migrated

    await oldFile.copy(newFile.path);
  } catch (_) {
    // Best-effort; a clean empty database will be created if this fails.
  }
}

// Returns the color for a trend value based on whether it is moving toward
// the user's goal. Compares today's trend value to the previous day's.
// Colours: Lastenheft "Richtung / weg vom Ziel" (TortoColors.towardGoal /
// awayFromGoal). Neutral = the trend-line accent (TortoColors.trendLine), used
// when no comparison is possible, the trend is flat, or the goal is Maintain.
Color goalColor({
  required double? currentTrend,
  required double? previousTrend,
  required WeightGoal goal,
  required bool isDark,
}) {
  final c =
      TortoColors.forBrightness(isDark ? Brightness.dark : Brightness.light);
  return switch (goalDirection(currentTrend, previousTrend, goal)) {
    true => c.towardGoal,
    false => c.awayFromGoal,
    null => c.trendLine,
  };
}

// Same decision as [goalColor] but with the pre-v0.6 colours. Only the graph
// chart uses it: the chart keeps its colours exactly
// as they were.
Color chartGoalColor({
  required double? currentTrend,
  required double? previousTrend,
  required WeightGoal goal,
  required bool isDark,
}) {
  final neutral = isDark ? Colors.orange[300]! : Colors.deepOrange;
  final good = isDark ? Colors.green[300]! : Colors.green[700]!;
  final bad = isDark ? Colors.red[300]! : Colors.red[700]!;
  return switch (goalDirection(currentTrend, previousTrend, goal)) {
    true => good,
    false => bad,
    null => neutral,
  };
}

/// true = trend moves toward the goal, false = away from it, null = neutral
/// (a value is missing, the trend is flat (< 0.01 kg), or the goal is Maintain).
bool? goalDirection(double? current, double? previous, WeightGoal goal) {
  if (current == null || previous == null) return null;
  if (goal == WeightGoal.maintain) return null;
  final delta = current - previous;
  if (delta.abs() < 0.01) return null;
  return goal == WeightGoal.lose ? delta < 0 : delta > 0;
}

// Catches any unhandled Dart exception and shows it on screen so we can
// read the error message without needing a logcat reader or debugger.
void _showCrashScreen(Object error, StackTrace stack) {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MaterialApp(
    home: Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'tortotrack crashed',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.red),
              ),
              const SizedBox(height: 12),
              Text(error.toString(),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Text(stack.toString(),
                  style:
                      const TextStyle(fontSize: 11, fontFamily: 'monospace')),
            ],
          ),
        ),
      ),
    ),
  ));
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, mode, _) => MaterialApp(
        title: 'tortotrack',
        themeMode: mode,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        home: const AppShell(),
      ),
    );
  }
}

/// The app frame from the v0.6 mockup: dark app bar "tortotrack" with four
/// tabs (icon + label) and the tab pages below. Today is the start tab.
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    this.today,
    this.list,
    this.graph,
    this.deleteAllData,
  });

  /// Start tab content; `null` = the default [TodayScreen] on the app-wide
  /// database. Goldens inject a TodayScreen with a test database and clock.
  final Widget? today;

  /// List and Graph tab content; `null` = the real screens. Widget tests
  /// inject stand-ins because the real screens need the database.
  final Widget? list;
  final Widget? graph;

  /// Passed to [SettingsScreen.deleteAllData] (test hook).
  final Future<void> Function()? deleteAllData;

  /// Height of the tab row below the title bar (mockup: 56 px).
  static const double navRowHeight = 56;
  static const double _indicatorWeight = 3;

  // Order matters: index 0 is the start tab.
  static const _tabs = [
    (NavIconKind.today, 'Today'),
    (NavIconKind.list, 'List'),
    (NavIconKind.graph, 'Graph'),
    (NavIconKind.settings, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      initialIndex: 0,
      length: _tabs.length,
      child: _ShellFrame(shell: this),
    );
  }
}

/// Scaffold of [AppShell] below the [DefaultTabController]. Stateful because
/// it owns the nested Navigators of the tabs and the tab-change listener.
///
/// Navigation rule (owner, after v0.6.0): a tab with its own nested Navigator
/// (today only Settings) always starts on its root page. Leaving the tab (tap
/// or swipe) and re-tapping the already active tab both pop it back to the
/// root. System back on a sub-page is handled inside the tab
/// (NavigatorPopHandler in SettingsScreen) and also lands on the root first.
class _ShellFrame extends StatefulWidget {
  const _ShellFrame({required this.shell});
  final AppShell shell;

  @override
  State<_ShellFrame> createState() => _ShellFrameState();
}

class _ShellFrameState extends State<_ShellFrame> {
  /// Tab index of Settings in [AppShell._tabs].
  static const _settingsIndex = 3;

  final _settingsNav = GlobalKey<NavigatorState>();

  /// Nested Navigator per tab index. A tab that gets its own Navigator later
  /// only needs an entry here to follow the same rule.
  late final Map<int, GlobalKey<NavigatorState>> _tabNavigators = {
    _settingsIndex: _settingsNav,
  };

  TabController? _controller;

  /// Tab that was settled on last. Updated only once a tab change has
  /// finished, so a tap on the tab bar can still tell "re-tap" from "switch".
  int _settledIndex = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DefaultTabController.of(context);
    if (controller == _controller) return;
    _controller?.removeListener(_onTabChanged);
    _controller = controller..addListener(_onTabChanged);
    _settledIndex = controller.index;
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTabChanged);
    super.dispose();
  }

  // Fires for taps (start and end of the tab animation) and swipes. Waiting
  // until the change has settled means the old tab is already off screen, so
  // its pop to the root is not visible.
  void _onTabChanged() {
    final controller = _controller!;
    if (controller.indexIsChanging) return;
    if (controller.index == _settledIndex) return;
    _popToRoot(_settledIndex);
    _settledIndex = controller.index;
  }

  // TabBar.onTap runs on every tap, also on the active tab. A tap on another
  // tab starts an animation (indexIsChanging), a re-tap does not.
  void _onTabTapped(int index) {
    if (_controller!.indexIsChanging) return;
    if (index == _settledIndex) _popToRoot(index);
  }

  void _popToRoot(int tabIndex) {
    _tabNavigators[tabIndex]?.currentState?.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    final c = TortoColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('tortotrack'),
        bottom: TabBar(
          // TabBar height = tab height + indicatorWeight. Mockup: 56 px
          // cells with a 3 px border-bottom (box-sizing: border-box), i.e.
          // content centred in 53 px + 3 px indicator = 56 px nav row.
          indicatorWeight: AppShell._indicatorWeight,
          onTap: _onTabTapped,
          tabs: [
            for (final (icon, label) in AppShell._tabs)
              Tab(
                // Mockup: 24 px icon, 2 px gap, 12 px label.
                height: AppShell.navRowHeight - AppShell._indicatorWeight,
                iconMargin: const EdgeInsets.only(bottom: 2),
                icon: NavIcon(icon, color: c.onAppBar),
                text: label,
              ),
          ],
        ),
      ),
      body: TabBarView(
        children: [
          // The "Suggested limits" link and the 5 kg hint on Today open
          // the real Suggested limits page.
          // Only here does Today get the real update checker (GitHub tags,
          // at most once per 24 h, opt-out on About); tests inject [today]
          // and never reach the network.
          shell.today ??
              TodayScreen(
                onOpenSuggestedLimits: openSuggestedLimits,
                updateChecker: UpdateChecker(currentVersion: appVersion),
              ),
          shell.list ?? const TableScreen(),
          shell.graph ?? const GraphScreen(),
          SettingsScreen(
            deleteAllData: shell.deleteAllData,
            navigatorKey: _settingsNav,
          ),
        ],
      ),
    );
  }
}

// A demo build must never touch the settings file of the normal app. The normal
// app is played by the real Linux plugin, working in the same temporary folder.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
// ignore: depend_on_referenced_packages
import 'package:path_provider_linux/path_provider_linux.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_linux/shared_preferences_linux.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:tortotrack/src/demo_prefs.dart';

/// Keeps the plugins inside the temporary folder of the test.
class _TempPaths extends PathProviderLinux {
  _TempPaths(this.dir);
  final Directory dir;

  @override
  Future<String?> getApplicationSupportPath() async => dir.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late File real;
  late File demo;
  final oldPaths = PathProviderPlatform.instance;
  final oldStore = SharedPreferencesStorePlatform.instance;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('demo_prefs_test');
    real = File(p.join(dir.path, 'shared_preferences.json'));
    demo = File(p.join(dir.path, 'shared_preferences-demo.json'));
    PathProviderPlatform.instance = _TempPaths(dir);
    SharedPreferences.resetStatic();
  });
  tearDown(() {
    PathProviderPlatform.instance = oldPaths;
    SharedPreferencesStorePlatform.instance = oldStore;
    SharedPreferences.resetStatic();
    dir.deleteSync(recursive: true);
  });

  /// The normal app with its settings read into memory, as while it runs.
  Future<SharedPreferencesLinux> normalApp() async {
    final app = SharedPreferencesLinux()..pathProvider = _TempPaths(dir);
    await app.getAll();
    return app;
  }

  Map<String, Object?> content(File file) =>
      jsonDecode(file.readAsStringSync()) as Map<String, Object?>;

  test('demo and normal app run at once without changing each other', () async {
    real.writeAsStringSync('{"flutter.goal":"gain","flutter.useLbs":true}');
    final normal = await normalApp();

    await useDemoPrefs();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty); // sees nothing of the real settings
    await prefs.setString('goal', 'maintain');

    await normal.setValue('String', 'flutter.theme', 'dark');
    final before = real.readAsStringSync();
    await prefs.setString('goal', 'lose');
    await prefs.setBool('useLbs', false);
    await prefs.remove('useLbs');
    expect(real.readAsStringSync(), before);
    await prefs.clear();
    await prefs.setString('goal', 'lose');

    expect(content(real),
        {'flutter.goal': 'gain', 'flutter.useLbs': true, 'flutter.theme': 'dark'});
    expect(content(demo), {'flutter.goal': 'lose'});

    // And the other way round.
    await normal.setValue('String', 'flutter.goal', 'maintain');
    expect(content(demo), {'flutter.goal': 'lose'});
  });

  test('a demo build never creates the real file', () async {
    await useDemoPrefs();
    await (await SharedPreferences.getInstance()).setInt('x', 1);
    expect(dir.listSync().map((f) => p.basename(f.path)),
        ['shared_preferences-demo.json']);
  });

  test('demo settings survive a restart, with their types', () async {
    await useDemoPrefs();
    final first = await SharedPreferences.getInstance();
    await first.setString('s', 'dark');
    await first.setBool('b', true);
    await first.setInt('i', 400);
    await first.setDouble('d', 80);
    await first.setStringList('l', ['a', 'b']);
    await first.setString('gone', 'x');
    await first.remove('gone');

    SharedPreferences.resetStatic();
    await useDemoPrefs();
    final second = await SharedPreferences.getInstance();
    expect(second.getString('s'), 'dark');
    expect(second.getBool('b'), isTrue);
    expect(second.getInt('i'), 400);
    expect(second.getDouble('d'), 80);
    expect(second.getStringList('l'), ['a', 'b']);
    expect(second.containsKey('gone'), isFalse);

    await second.clear();
    SharedPreferences.resetStatic();
    await useDemoPrefs();
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });

  test('a damaged demo file starts afresh', () async {
    demo.writeAsStringSync('{"flutter.goal":');
    await useDemoPrefs();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
    await prefs.setString('goal', 'gain');
    expect(content(demo), {'flutter.goal': 'gain'});
  });
}

// The settings of a demo build (see seedDemoData in demo_data.dart).
//
// On Linux the shared_preferences plugin reads its file once and later writes
// the whole file from memory. Two apps on one file therefore undo each other's
// changes, even if their keys differ. So a demo build does not use the plugin's
// storage at all: it keeps its settings in a file of its own.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
// Always there: shared_preferences itself is built on this package, but does
// not export the class that a storage has to extend.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/types.dart';

/// Settings file of a demo build. Must differ from the plugin's own
/// `shared_preferences.json` in the same folder.
const String demoPrefsFileName = 'shared_preferences-demo.json';

/// Sends every SharedPreferences call to the demo file. Has to run before the
/// first `SharedPreferences.getInstance()`.
Future<void> useDemoPrefs() async {
  final dir = await getApplicationSupportDirectory();
  SharedPreferencesStorePlatform.instance =
      DemoPrefsStore(File(p.join(dir.path, demoPrefsFileName)));
}

/// Settings in memory that are written to [file] after every change.
class DemoPrefsStore extends InMemorySharedPreferencesStore {
  DemoPrefsStore(this.file) : super.withData(_read(file));

  final File file;

  static Map<String, Object> _read(File file) {
    try {
      return (jsonDecode(file.readAsStringSync()) as Map).cast<String, Object>();
    } catch (_) {
      return {}; // first start or damaged file: demo settings start afresh
    }
  }

  Future<bool> _write() async {
    // An empty prefix matches every key.
    final all = await getAllWithParameters(
        GetAllParameters(filter: PreferencesFilter(prefix: '')));
    await file.parent.create(recursive: true);
    file.writeAsStringSync(jsonEncode(all));
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    await super.setValue(valueType, key, value);
    return _write();
  }

  @override
  Future<bool> remove(String key) async {
    await super.remove(key);
    return _write();
  }

  // clear() and clearWithPrefix() end up here, too.
  @override
  Future<bool> clearWithParameters(ClearParameters parameters) async {
    await super.clearWithParameters(parameters);
    return _write();
  }
}

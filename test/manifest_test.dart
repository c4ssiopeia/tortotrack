// Guards the release manifest (decision D5 + E25): INTERNET only for the
// update check, and still no Android backup of the health data.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release manifest: INTERNET only, no backup, extraction rules', () {
    final xml = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(xml, contains('android:allowBackup="false"'));
    expect(xml, contains('android:fullBackupContent="false"'));
    expect(
      xml,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    // Exactly one permission: INTERNET for the update check.
    final perms = RegExp(r'<uses-permission\s+android:name="([^"]+)"')
        .allMatches(xml)
        .map((m) => m.group(1))
        .toList();
    expect(perms, ['android.permission.INTERNET']);
  });
}

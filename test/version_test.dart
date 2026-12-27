// Guards the one hard-coded version string (About page) against drifting
// from pubspec.yaml, the version Android/Linux builds actually carry.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/pages/about_screen.dart';

void main() {
  test("About's appVersion equals the pubspec version (without +build)",
      () {
    // `flutter test` runs with the package root as working directory.
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$',
            multiLine: true)
        .firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec.yaml needs version: X.Y.Z+N');
    expect(appVersion, match!.group(1));
  });
}

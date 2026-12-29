// Platform channel to the phone's network settings: only a plain `true` from
// Android counts as "opened", and no answer may throw.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/src/network_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() =>
      messenger.setMockMethodCallHandler(networkSettingsChannel, null));

  test('sends one call without arguments and accepts true', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(networkSettingsChannel, (call) async {
      calls.add(call);
      return true;
    });
    expect(await openNetworkSettings(), isTrue);
    expect(calls.single.method, 'openNetworkSettings');
    expect(calls.single.arguments, isNull);
  });

  test('every other answer counts as not opened', () async {
    for (final answer in <Object?>[false, null, 1, 'true', <Object?>[true]]) {
      messenger.setMockMethodCallHandler(
          networkSettingsChannel, (_) async => answer);
      expect(await openNetworkSettings(), isFalse, reason: '$answer');
    }
  });

  test('an error or a missing handler counts as not opened', () async {
    messenger.setMockMethodCallHandler(networkSettingsChannel,
        (_) async => throw PlatformException(code: 'x'));
    expect(await openNetworkSettings(), isFalse);
    messenger.setMockMethodCallHandler(networkSettingsChannel, null);
    expect(await openNetworkSettings(), isFalse);
  });

  test('the Android side listens on the same channel and method', () {
    final kotlin = File(
            'android/app/src/main/kotlin/app/tortotrack/MainActivity.kt')
        .readAsStringSync();
    expect(kotlin, contains('"${networkSettingsChannel.name}"'));
    expect(kotlin, contains('"openNetworkSettings" ->'));
  });
}

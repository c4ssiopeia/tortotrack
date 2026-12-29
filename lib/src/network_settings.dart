// Opens the phone's settings page with the network switches of this app
// (Android only; the other end is MainActivity.kt). No package is needed for
// this one call, and nothing about the user or the data goes over the channel.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

@visibleForTesting
const MethodChannel networkSettingsChannel =
    MethodChannel('app.tortotrack/network_settings');

/// Opens the app's data usage page or, if the phone has none, its app info
/// page. Returns whether one of them opened; never throws. Only a plain
/// `true` from the platform counts.
Future<bool> openNetworkSettings() async {
  try {
    final Object? opened = await networkSettingsChannel
        .invokeMethod<Object?>('openNetworkSettings');
    return opened == true;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false; // not Android
  }
}

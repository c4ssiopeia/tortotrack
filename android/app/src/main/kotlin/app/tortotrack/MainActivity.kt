package app.tortotrack

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Counterpart of lib/src/network_settings.dart. One method without
        // arguments: the pages and the package name are fixed here.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.tortotrack/network_settings",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openNetworkSettings" -> result.success(openNetworkSettings())
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Opens this app's data usage page, where some systems (such as /e/OS)
     * have the switch "Allow network access", or else its app info page.
     * Returns whether one of them opened.
     */
    private fun openNetworkSettings(): Boolean =
        openAppPage(Settings.ACTION_IGNORE_BACKGROUND_DATA_RESTRICTIONS_SETTINGS) ||
            openAppPage(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)

    private fun openAppPage(action: String): Boolean =
        try {
            startActivity(Intent(action, Uri.fromParts("package", packageName, null)))
            true
        } catch (_: RuntimeException) {
            // No such page (ActivityNotFoundException) or not open to other
            // apps (SecurityException).
            false
        }
}

package app.burbeat

import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Tells Dart ("burbeat/device") this phone's maker, model and Android version,
 *  shown on the PC once it's paired. */
object DeviceInfo {
    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, "burbeat/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "info" -> result.success(
                    mapOf(
                        "maker" to Build.MANUFACTURER,
                        "model" to Build.MODEL,
                        "android" to Build.VERSION.RELEASE,
                    )
                )
                else -> result.notImplemented()
            }
        }
    }
}

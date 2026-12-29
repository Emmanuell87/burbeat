// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

package app.burbeat

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Tells Dart ("burbeat/device") this phone's maker, model and Android version,
 *  shown on the PC once it's paired, and opens web pages for it. */
object DeviceInfo {
    fun attach(messenger: BinaryMessenger, context: Context) {
        MethodChannel(messenger, "burbeat/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "info" -> result.success(
                    mapOf(
                        "maker" to Build.MANUFACTURER,
                        "model" to Build.MODEL,
                        "android" to Build.VERSION.RELEASE,
                    )
                )
                "open" -> result.success(open(context, call.arguments as String))
                else -> result.notImplemented()
            }
        }
    }

    /** Opens [link] in the browser; false if there's none. */
    private fun open(context: Context, link: String): Boolean = try {
        context.startActivity(
            Intent(Intent.ACTION_VIEW, Uri.parse(link)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        )
        true
    } catch (e: ActivityNotFoundException) {
        false
    }
}

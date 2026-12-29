// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

package app.burbeat

import android.os.StatFs
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Tells Dart ("burbeat/storage") the free space on the disk of a folder. */
object StorageInfo {
    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, "burbeat/storage").setMethodCallHandler { call, result ->
            when (call.method) {
                "freeBytes" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("no_path", "A folder is needed", null)
                    } else {
                        result.success(runCatching { StatFs(path).availableBytes }.getOrNull())
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}

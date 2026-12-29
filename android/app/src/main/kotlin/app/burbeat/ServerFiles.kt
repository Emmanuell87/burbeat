// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

package app.burbeat

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.zip.ZipInputStream
import kotlin.concurrent.thread

/**
 * The server that comes with the app ("burbeat/server"), if this build has it
 * (burbeat.server in local.properties): "has" says so, and "unpack" gives
 * where its files are, unpacked the first time each version of the app opens.
 *
 * Its programs stay where Android installed them, the only place it runs
 * programs from.
 */
class ServerFiles(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private val programs = context.applicationInfo.nativeLibraryDir

    // The processor the app runs as: the programs installed are for it.
    private val abi =
        (if (Process.is64Bit()) Build.SUPPORTED_64_BIT_ABIS else Build.SUPPORTED_32_BIT_ABIS)
            .firstOrNull()

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, "burbeat/server").setMethodCallHandler { call, result ->
            when (call.method) {
                "has" -> result.success(has())
                "unpack" -> thread {
                    val folder = runCatching { unpack() }
                    main.post {
                        folder.fold(
                            { result.success(mapOf("folder" to it.path, "programs" to programs)) },
                            { result.error("unpack", it.toString(), null) },
                        )
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun has(): Boolean =
        File(programs, "libpy.so").exists() &&
            context.assets.list("")?.contains("dyn-$abi.zip") == true

    @Synchronized
    private fun unpack(): File {
        val folder = File(context.filesDir, "server_files")
        val version =
            context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime.toString()
        val mark = File(folder, ".version")
        if (mark.exists() && mark.readText() == version) return folder
        // Aside, and in its place when it's whole.
        val new = File(context.filesDir, "server_files.new")
        new.deleteRecursively()
        for (name in listOf("server.zip", "dyn-$abi.zip")) {
            ZipInputStream(context.assets.open(name).buffered(1 shl 16)).use { zip ->
                while (true) {
                    val entry = zip.nextEntry ?: break
                    if (entry.isDirectory) continue
                    val file = File(new, entry.name)
                    file.parentFile!!.mkdirs()
                    file.outputStream().use { zip.copyTo(it, 1 shl 16) }
                }
            }
        }
        File(new, ".version").writeText(version)
        folder.deleteRecursively()
        check(new.renameTo(folder)) { "couldn't put the server in its place" }
        return folder
    }
}

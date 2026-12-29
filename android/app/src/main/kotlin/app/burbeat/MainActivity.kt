// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

package app.burbeat

import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : AudioServiceFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NetworkWatch(applicationContext).attach(flutterEngine.dartExecutor.binaryMessenger)
        StorageInfo.attach(flutterEngine.dartExecutor.binaryMessenger)
        DeviceInfo.attach(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        ServerFiles(applicationContext).attach(flutterEngine.dartExecutor.binaryMessenger)
    }
}

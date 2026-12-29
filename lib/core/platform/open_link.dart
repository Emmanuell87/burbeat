// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/services.dart';

import '../utils/logging.dart';

/// Opens a web page in the browser. False: it couldn't.
Future<bool> openLink(Uri link) async {
  // Only pages: the system opens programs and files this way too.
  if (link.scheme != 'https') return false;
  try {
    if (Platform.isAndroid) {
      return await const MethodChannel(
            'burbeat/device',
          ).invokeMethod<bool>('open', '$link') ??
          false;
    }
    if (Platform.isWindows) {
      await Process.start('rundll32.exe', [
        'url.dll,FileProtocolHandler',
        '$link',
      ]);
      return true;
    }
  } catch (e) {
    logW('[Link] $e');
  }
  return false;
}

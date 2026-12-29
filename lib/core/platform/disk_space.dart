// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

import '../utils/logging.dart';

/// Free space on the disk that holds [path], in bytes; null if it can't be
/// told. Android asks the system ("burbeat/storage"); Windows, the disk itself.
Future<int?> freeSpaceAt(String path) async {
  try {
    if (Platform.isAndroid) {
      return await _channel.invokeMethod<int>('freeBytes', {'path': path});
    }
    if (Platform.isWindows) return _windowsFree(path);
  } catch (e) {
    logW('[Storage] free space: $e');
  }
  return null;
}

const _channel = MethodChannel('burbeat/storage');

typedef _FreeNative =
    Int32 Function(
      Pointer<Utf16> dir,
      Pointer<Uint64> available,
      Pointer<Uint64> total,
      Pointer<Uint64> free,
    );
typedef _FreeDart =
    int Function(
      Pointer<Utf16> dir,
      Pointer<Uint64> available,
      Pointer<Uint64> total,
      Pointer<Uint64> free,
    );

int? _windowsFree(String path) {
  final getFree = DynamicLibrary.open(
    'kernel32.dll',
  ).lookupFunction<_FreeNative, _FreeDart>('GetDiskFreeSpaceExW');
  return using((arena) {
    final available = arena<Uint64>();
    final ok = getFree(
      path.toNativeUtf16(allocator: arena),
      available,
      nullptr,
      nullptr,
    );
    return ok == 0 ? null : available.value;
  });
}

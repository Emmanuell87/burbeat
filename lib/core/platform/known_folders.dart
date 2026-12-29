// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import '../utils/logging.dart';

/// Windows' Music folder, wherever the user has it (path_provider doesn't
/// give it).
String windowsMusicDir() {
  try {
    if (_knownFolder(_music) case final path?) return path;
  } catch (e) {
    logW('[Storage] Music folder: $e');
  }
  return p.join(Platform.environment['USERPROFILE'] ?? '', 'Music');
}

const _music = '{4BD8D571-6D19-48D3-BE97-422220080E43}';

String? _knownFolder(String guid) {
  final ole32 = DynamicLibrary.open('ole32.dll');
  final parse = ole32
      .lookupFunction<
        Int32 Function(Pointer<Utf16>, Pointer<Uint8>),
        int Function(Pointer<Utf16>, Pointer<Uint8>)
      >('CLSIDFromString');
  final free = ole32
      .lookupFunction<Void Function(Pointer), void Function(Pointer)>(
        'CoTaskMemFree',
      );
  final ask = DynamicLibrary.open('shell32.dll')
      .lookupFunction<
        Int32 Function(Pointer<Uint8>, Uint32, IntPtr, Pointer<Pointer<Utf16>>),
        int Function(Pointer<Uint8>, int, int, Pointer<Pointer<Utf16>>)
      >('SHGetKnownFolderPath');
  return using((arena) {
    final id = arena<Uint8>(16);
    final out = arena<Pointer<Utf16>>();
    if (parse(guid.toNativeUtf16(allocator: arena), id) != 0) return null;
    final ok = ask(id, 0, 0, out) == 0;
    final path = ok ? out.value.toDartString() : null;
    free(out.value);
    return path;
  });
}

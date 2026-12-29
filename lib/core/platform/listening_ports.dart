// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:ffi';

import 'package:ffi/ffi.dart';

import '../utils/logging.dart';

/// Windows: whether a program listens at [port], at any of the PC's
/// addresses. False if it can't be known.
bool windowsListensAt(int port) {
  try {
    // An address of 4 bytes, or of 16: how long each row is, and where its
    // port starts.
    return _listens(port, family: 2, row: 24, at: 8) ||
        _listens(port, family: 23, row: 56, at: 20);
  } catch (e) {
    logW('[Server] ports in use: $e');
    return false;
  }
}

bool _listens(
  int port, {
  required int family,
  required int row,
  required int at,
}) {
  final ask = DynamicLibrary.open('iphlpapi.dll')
      .lookupFunction<
        Uint32 Function(
          Pointer<Uint8>,
          Pointer<Uint32>,
          Int32,
          Uint32,
          Int32,
          Uint32,
        ),
        int Function(Pointer<Uint8>, Pointer<Uint32>, int, int, int, int)
      >('GetExtendedTcpTable');
  const listeners = 3; // TCP_TABLE_OWNER_PID_LISTENER
  const tooSmall = 122;
  return using((arena) {
    final size = arena<Uint32>();
    ask(nullptr, size, 0, family, listeners, 0);
    // It can grow between both calls.
    for (var i = 0; i < 5; i++) {
      final table = arena<Uint8>(size.value);
      final result = ask(table, size, 0, family, listeners, 0);
      if (result == tooSmall) continue;
      if (result != 0) throw StateError('GetExtendedTcpTable: $result');
      final rows = table.cast<Uint32>().value;
      for (var r = 0; r < rows; r++) {
        final p = 4 + r * row + at;
        if (table[p] << 8 | table[p + 1] == port) return true;
      }
      return false;
    }
    throw StateError('GetExtendedTcpTable: it keeps growing');
  });
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Windows: the window in front (the one the keyboard goes to). No-op on
/// other systems.
abstract final class Foreground {
  static const _styleIndex = -16; // GWL_STYLE
  static const _caption = 0x00C00000; // WS_CAPTION
  static const _nearest = 2; // MONITOR_DEFAULTTONEAREST

  /// The desktop itself: as large as the screen, and no app.
  static const _desktop = {'Progman', 'WorkerW'};

  static final _user32 = DynamicLibrary.open('user32.dll');
  static final _front = _user32
      .lookupFunction<IntPtr Function(), int Function()>('GetForegroundWindow');
  static final _bringFront = _user32
      .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
        'SetForegroundWindow',
      );
  static final _getStyle = _user32
      .lookupFunction<IntPtr Function(IntPtr, Int32), int Function(int, int)>(
        'GetWindowLongPtrW',
      );
  static final _getRect = _user32
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<_Rect>),
        int Function(int, Pointer<_Rect>)
      >('GetWindowRect');
  static final _getClass = _user32
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Utf16>, Int32),
        int Function(int, Pointer<Utf16>, int)
      >('GetClassNameW');
  static final _monitorOf = _user32
      .lookupFunction<IntPtr Function(IntPtr, Uint32), int Function(int, int)>(
        'MonitorFromWindow',
      );
  static final _monitorInfo = _user32
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<_MonitorInfo>),
        int Function(int, Pointer<_MonitorInfo>)
      >('GetMonitorInfoW');

  /// Whether another app (a game, a video) is in front and fills the screen
  /// that [window], ours, is on.
  static bool fullScreenOver(int window) {
    if (!Platform.isWindows) return false;
    final front = _front();
    if (front == 0 || front == window) return false;
    if (_getStyle(front, _styleIndex) & _caption == _caption) return false;
    final screen = _monitorOf(front, _nearest);
    if (screen != _monitorOf(window, _nearest)) return false;
    return using((arena) {
      final name = arena<Uint16>(64).cast<Utf16>();
      _getClass(front, name, 64);
      if (_desktop.contains(name.toDartString())) return false;
      final rect = arena<_Rect>();
      final info = arena<_MonitorInfo>()..ref.size = sizeOf<_MonitorInfo>();
      if (_getRect(front, rect) == 0 || _monitorInfo(screen, info) == 0) {
        return false;
      }
      final r = rect.ref, m = info.ref.screen;
      return r.left <= m.left &&
          r.top <= m.top &&
          r.right >= m.right &&
          r.bottom >= m.bottom;
    });
  }

  /// The window in front (0: none, or not Windows).
  static int get current => Platform.isWindows ? _front() : 0;

  /// The keyboard back to [before], if [window], ours, took it.
  static void giveBack(int before, {required int window}) {
    if (before != 0 && before != window && current == window) {
      _bringFront(before);
    }
  }

  /// Runs [change] to [window], ours, without it taking the keyboard from
  /// the app in front (moving or resizing a window brings it to the front).
  static Future<void> keep(int window, Future<void> Function() change) async {
    if (!Platform.isWindows) return change();
    final before = _front();
    try {
      await change();
    } finally {
      giveBack(before, window: window);
    }
  }
}

final class _Rect extends Struct {
  @Int32()
  external int left;
  @Int32()
  external int top;
  @Int32()
  external int right;
  @Int32()
  external int bottom;
}

final class _MonitorInfo extends Struct {
  @Uint32()
  external int size;
  external _Rect screen;
  external _Rect work;
  @Uint32()
  external int flags;
}

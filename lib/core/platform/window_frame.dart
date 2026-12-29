// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:ffi';
import 'dart:io';
import 'dart:ui' show Offset, Rect;

import 'package:ffi/ffi.dart';

/// Windows: takes the window's frame off, and puts it back.
///
/// Hiding the title bar isn't enough for a window as small as the bubble:
/// with a frame style, Windows still gives it a minimum width (it came out
/// wider than tall), an outline and its own rounded corners. As a plain
/// popup it has none of them. It still says it can be minimized: if not, the
/// taskbar's button tells nothing while it's the active window (the runner
/// turns that into a call, see opened_again.h). No-op on other systems.
abstract final class WindowFrame {
  static const _styleIndex = -16; // GWL_STYLE
  static const _popup = 0x80000000; // WS_POPUP
  static const _frame = 0x00CF0000; // WS_OVERLAPPEDWINDOW
  static const _minimizable = 0x000A0000; // WS_MINIMIZEBOX | WS_SYSMENU

  static const _accentPolicy = 19; // WCA_ACCENT_POLICY
  static const _accentDisabled = 0; // ACCENT_DISABLED

  /// SWP_NOSIZE | SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE |
  /// SWP_FRAMECHANGED: only the frame, measured again.
  static const _frameOnly = 0x0001 | 0x0002 | 0x0004 | 0x0010 | 0x0020;

  static final _user32 = DynamicLibrary.open('user32.dll');
  static final _getStyle = _user32
      .lookupFunction<IntPtr Function(IntPtr, Int32), int Function(int, int)>(
        'GetWindowLongPtrW',
      );
  static final _setStyle = _user32
      .lookupFunction<
        IntPtr Function(IntPtr, Int32, IntPtr),
        int Function(int, int, int)
      >('SetWindowLongPtrW');
  static final _setPos = _user32
      .lookupFunction<
        Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32),
        int Function(int, int, int, int, int, int, int)
      >('SetWindowPos');

  /// The frame taken off, to put back the same one.
  static int? _taken;

  static void remove(int window) {
    if (!Platform.isWindows || _taken != null) return;
    final style = _getStyle(window, _styleIndex);
    _taken = style & _frame;
    _apply(window, (style & ~_frame) | _popup | _minimizable);
  }

  static void restore(int window) {
    final taken = _taken;
    if (!Platform.isWindows || taken == null) return;
    _taken = null;
    final style = _getStyle(window, _styleIndex);
    _apply(window, (style & ~_popup & ~_frame) | taken);
  }

  /// SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE.
  static const _moveOnly = 0x0001 | 0x0004 | 0x0010;

  /// Moves the window to [at] (in the screen's own pixels) without making it
  /// the active one, as window_manager does: Windows then takes it for open
  /// already, and a press of its taskbar button tells nothing. False if it
  /// couldn't.
  static bool move(int window, Offset at) =>
      Platform.isWindows &&
      _setPos(window, 0, at.dx.toInt(), at.dy.toInt(), 0, 0, _moveOnly) != 0;

  static const _normal = 1; // SW_SHOWNORMAL
  static const _maximized = 3; // SW_SHOWMAXIMIZED
  static const _nearest = 2; // MONITOR_DEFAULTTONEAREST

  static final _getPlacement = _user32
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<_Placement>),
        int Function(int, Pointer<_Placement>)
      >('GetWindowPlacement');
  static final _setPlacement = _user32
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<_Placement>),
        int Function(int, Pointer<_Placement>)
      >('SetWindowPlacement');
  static final _monitorOf = _user32
      .lookupFunction<IntPtr Function(IntPtr, Uint32), int Function(int, int)>(
        'MonitorFromWindow',
      );
  static final _monitorInfo = _user32
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<_MonitorInfo>),
        int Function(int, Pointer<_MonitorInfo>)
      >('GetMonitorInfoW');

  /// A maximized window made a normal one as large as its screen (so it
  /// isn't seen to shrink on the way): window_manager's full screen leaves a
  /// maximized one with its title bar, over the taskbar. Returns what
  /// [maximizeAgain] needs; null if it wasn't maximized.
  static ({int left, int top, int right, int bottom})? unmaximize(int window) {
    if (!Platform.isWindows) return null;
    return using((arena) {
      final at = arena<_Placement>()..ref.length = sizeOf<_Placement>();
      if (_getPlacement(window, at) == 0 || at.ref.show != _maximized) {
        return null;
      }
      final info = arena<_MonitorInfo>()..ref.size = sizeOf<_MonitorInfo>();
      if (_monitorInfo(_monitorOf(window, _nearest), info) == 0) return null;
      final normal = at.ref.normal;
      final before = (
        left: normal.left,
        top: normal.top,
        right: normal.right,
        bottom: normal.bottom,
      );
      at.ref.show = _normal;
      at.ref.normal = info.ref.screen;
      return _setPlacement(window, at) == 0 ? null : before;
    });
  }

  /// Maximizes the window, with the size it had [before] for when it isn't.
  static void maximizeAgain(
    int window,
    ({int left, int top, int right, int bottom}) before,
  ) {
    if (!Platform.isWindows) return;
    using((arena) {
      final at = arena<_Placement>()..ref.length = sizeOf<_Placement>();
      // First only maximized: with another size too, Windows takes it to that
      // size before, and it's seen to shrink and grow.
      if (_getPlacement(window, at) == 0) return;
      at.ref.show = _maximized;
      _setPlacement(window, at);
      if (_getPlacement(window, at) == 0) return;
      at.ref.show = _maximized;
      at.ref.normal
        ..left = before.left
        ..top = before.top
        ..right = before.right
        ..bottom = before.bottom;
      _setPlacement(window, at);
    });
  }

  /// Leaves only [parts] of the window (in its own pixels): the rest isn't
  /// drawn, and the mouse goes through it. Null: all of it again.
  static void clip(int window, List<Rect>? parts) {
    if (!Platform.isWindows) return;
    if (parts == null) {
      _setRegion(window, 0, 1);
      return;
    }
    final all = _rectRegion(0, 0, 0, 0);
    for (final r in parts) {
      final part = _rectRegion(
        r.left.floor(),
        r.top.floor(),
        r.right.ceil(),
        r.bottom.ceil(),
      );
      _combine(all, all, part, 2); // RGN_OR
      _deleteObject(part);
    }
    _setRegion(window, all, 1); // the window's from here on
  }

  static final _gdi32 = DynamicLibrary.open('gdi32.dll');
  static final _rectRegion = _gdi32
      .lookupFunction<
        IntPtr Function(Int32, Int32, Int32, Int32),
        int Function(int, int, int, int)
      >('CreateRectRgn');
  static final _combine = _gdi32
      .lookupFunction<
        Int32 Function(IntPtr, IntPtr, IntPtr, Int32),
        int Function(int, int, int, int)
      >('CombineRgn');
  static final _deleteObject = _gdi32
      .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
        'DeleteObject',
      );
  static final _setRegion = _user32
      .lookupFunction<
        Int32 Function(IntPtr, IntPtr, Int32),
        int Function(int, int, int)
      >('SetWindowRgn');

  /// Undoes window_manager's setBackgroundColor, which has no way back: any
  /// color it sets (black too) also paints over the title bar's own.
  static void clearBackground(int window) {
    if (!Platform.isWindows) return;
    final setAttribute = _user32
        .lookupFunction<
          Int32 Function(IntPtr, Pointer<_CompositionAttribute>),
          int Function(int, Pointer<_CompositionAttribute>)
        >('SetWindowCompositionAttribute');
    using((arena) {
      final accent = arena<_Accent>();
      accent.ref
        ..state = _accentDisabled
        ..flags = 0
        ..color = 0
        ..animation = 0;
      final attribute = arena<_CompositionAttribute>();
      attribute.ref
        ..attribute = _accentPolicy
        ..data = accent
        ..size = sizeOf<_Accent>();
      setAttribute(window, attribute);
    });
  }

  static void _apply(int window, int style) {
    _setStyle(window, _styleIndex, style);
    _setPos(window, 0, 0, 0, 0, 0, _frameOnly);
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

final class _Placement extends Struct {
  @Uint32()
  external int length;
  @Uint32()
  external int flags;
  @Uint32()
  external int show;
  @Int32()
  external int minimizedX;
  @Int32()
  external int minimizedY;
  @Int32()
  external int maximizedX;
  @Int32()
  external int maximizedY;
  external _Rect normal;
}

final class _MonitorInfo extends Struct {
  @Uint32()
  external int size;
  external _Rect screen;
  external _Rect work;
  @Uint32()
  external int flags;
}

final class _Accent extends Struct {
  @Int32()
  external int state;
  @Int32()
  external int flags;
  @Int32()
  external int color;
  @Int32()
  external int animation;
}

final class _CompositionAttribute extends Struct {
  @Int32()
  external int attribute;
  external Pointer<_Accent> data;
  @Uint32()
  external int size;
}

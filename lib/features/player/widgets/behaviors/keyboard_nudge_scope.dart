// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../../../../core/utils/text_input_focus.dart';

/// Top-level coordinator for keyboard “nudges” and global keys.
///
/// Place a single instance high in the tree. Children can register:
/// - **Global FAST handlers** (Shift+Left / Shift+Right) — for primary controls
/// - **Local handlers** (Left / Right) — owned by the focused widget
/// - **Global single-key handlers** (e.g., Space) — non-repeating actions
///
/// The scope implements its own press-and-hold repeat for arrow keys and
/// consumes OS-level `KeyRepeatEvent`s for arrows (and registered global keys)
/// to prevent duplicate invocations with `Shortcuts/Actions`.
class KeyboardNudgeScope extends StatefulWidget {
  const KeyboardNudgeScope({super.key, required this.child});

  /// Subtree participating in keyboard handling.
  final Widget child;

  /// Locates the nearest [KeyboardNudgeScopeState] up the tree.
  static KeyboardNudgeScopeState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<KeyboardNudgeScopeState>();

  @override
  State<KeyboardNudgeScope> createState() => KeyboardNudgeScopeState();
}

class KeyboardNudgeScopeState extends State<KeyboardNudgeScope> {
  // -------- FAST (Shift+Arrow) handlers --------
  VoidCallback? _fastLeft;
  VoidCallback? _fastRight;

  // -------- LOCAL (Arrow) handlers with ownership and optional TTL --------
  VoidCallback? _localLeft;
  VoidCallback? _localRight;
  String? _localOwner;
  Timer? _localExpiry;

  /// When non-null, the local owner expires after inactivity; renewed on activity.
  Duration? _localTtl;

  // -------- Built-in press-and-hold repeat for arrow keys --------
  Timer? _repeatTimer;
  LogicalKeyboardKey? _repeatingKey;

  // -------- Global single-key handlers (non-repeating) --------
  final Map<LogicalKeyboardKey, VoidCallback> _globalKeyHandlers = {};

  static const Duration _initialDelay = Duration(milliseconds: 260);
  static const Duration _repeatRate = Duration(milliseconds: 55);

  // ============================ Public API for wrappers ============================

  /// Registers or clears global FAST handlers (Shift+Left/Right).
  ///
  /// - To arm: pass `onLeft` and/or `onRight`.
  /// - To clear: pass both as `null`.
  void setFastHandlers({
    VoidCallback? onLeft,
    VoidCallback? onRight,
    String from = '', // kept for API compatibility; unused
  }) {
    _fastLeft = onLeft;
    _fastRight = onRight;
    if (_fastLeft == null && _fastRight == null) _stopRepeat();
  }

  /// Registers or clears LOCAL handlers (Left/Right) with **ownership** and optional **TTL**.
  ///
  /// Ownership:
  /// - `owner` identifies who currently owns the local handlers.
  /// - Only the current owner can clear local handlers.
  ///
  /// TTL:
  /// - `ttl == null`: no time-based expiration.
  /// - `ttl != null`: expires after inactivity; renewed on local activity.
  void setLocalHandlers({
    required String owner,
    VoidCallback? onLeft,
    VoidCallback? onRight,
    Duration? ttl,
  }) {
    final clearing = (onLeft == null && onRight == null);

    if (clearing) {
      if (_localOwner == owner) {
        _clearLocalHandlers();
      }
      return;
    }

    _localOwner = owner;
    _localLeft = onLeft;
    _localRight = onRight;
    _localTtl = ttl;
    _scheduleLocalExpiry(reset: true);
  }

  /// Registers or clears a **global single-key handler** (non-repeating).
  ///
  /// Use this for actions like Space (play/pause), M (mute), etc.
  /// - To arm: pass `onPressed`.
  /// - To clear: pass `onPressed: null`.
  ///
  /// Notes:
  /// - These handlers do **not** auto-repeat.
  /// - Space is ignored while a text field is actively editing (to preserve typing).
  void setGlobalKeyHandler({
    required LogicalKeyboardKey key,
    VoidCallback? onPressed,
  }) {
    if (onPressed == null) {
      _globalKeyHandlers.remove(key);
    } else {
      _globalKeyHandlers[key] = onPressed;
    }
  }

  // ============================ Internal helpers ============================

  void _scheduleLocalExpiry({bool reset = false}) {
    _localExpiry?.cancel();
    if (_localTtl == null) return;

    _localExpiry = Timer(_localTtl!, () {
      // If a local arrow is currently repeating, postpone expiration.
      final shift = HardwareKeyboard.instance.isShiftPressed;
      final isLocalRepeating =
          _repeatingKey != null &&
          !shift &&
          (_repeatingKey == LogicalKeyboardKey.arrowLeft ||
              _repeatingKey == LogicalKeyboardKey.arrowRight);

      if (isLocalRepeating) {
        _scheduleLocalExpiry(reset: true);
        return;
      }

      _clearLocalHandlers();
    });
  }

  void _bumpLocalTtlOnActivity() {
    if (_localTtl == null) return;
    _scheduleLocalExpiry(reset: true);
  }

  void _clearLocalHandlers() {
    _localExpiry?.cancel();
    _localExpiry = null;
    _localLeft = null;
    _localRight = null;
    _localOwner = null;
    _localTtl = null;
    _stopRepeat();
  }

  void _stopRepeat() {
    _repeatTimer?.cancel();
    _repeatTimer = null;
    _repeatingKey = null;
  }

  /// Starts the internal repeat loop for [key], invoking [invoke].
  ///
  /// [mode] is `"FAST"` or `"LOCAL"`; when `"LOCAL"`, activity bumps the TTL.
  void _startRepeat(
    LogicalKeyboardKey key,
    VoidCallback invoke, {
    required String mode,
  }) {
    if (_repeatingKey == key && _repeatTimer != null) return;
    _stopRepeat();
    _repeatingKey = key;

    if (mode == 'LOCAL') _bumpLocalTtlOnActivity();
    invoke(); // first tick immediately

    _repeatTimer = Timer(_initialDelay, () {
      _repeatTimer = Timer.periodic(_repeatRate, (_) {
        if (mode == 'LOCAL') _bumpLocalTtlOnActivity();
        invoke();
      });
    });
  }

  bool _handleDown(LogicalKeyboardKey key) {
    // Alt+Arrows belong to the navigation history, not to seeking.
    if (HardwareKeyboard.instance.isAltPressed) return false;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final hasFast = (_fastLeft != null || _fastRight != null);
    final hasLocal = (_localLeft != null || _localRight != null);

    // FAST (Shift+Arrows)
    if (shift && hasFast) {
      if (key == LogicalKeyboardKey.arrowLeft && _fastLeft != null) {
        _startRepeat(key, _fastLeft!, mode: 'FAST');
        return true;
      }
      if (key == LogicalKeyboardKey.arrowRight && _fastRight != null) {
        _startRepeat(key, _fastRight!, mode: 'FAST');
        return true;
      }
    }

    // LOCAL (Arrows)
    if (!shift && hasLocal) {
      if (key == LogicalKeyboardKey.arrowLeft && _localLeft != null) {
        _bumpLocalTtlOnActivity();
        _startRepeat(key, _localLeft!, mode: 'LOCAL');
        return true;
      }
      if (key == LogicalKeyboardKey.arrowRight && _localRight != null) {
        _bumpLocalTtlOnActivity();
        _startRepeat(key, _localRight!, mode: 'LOCAL');
        return true;
      }
    }

    return false;
  }

  bool _handleUp(LogicalKeyboardKey key) {
    if (key == _repeatingKey ||
        key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight) {
      _stopRepeat();
      return true;
    }
    return false;
  }

  bool _isTextEditingFocused() => isAnyTextFieldFocused;

  /// Central keyboard hook.
  ///
  /// - Consumes `KeyRepeatEvent` for arrows and registered global keys.
  /// - On `KeyDownEvent`, dispatches global single-key handlers first, then arrow logic.
  bool _onKey(KeyEvent event) {
    // Consume OS repeats for arrows and registered single-keys
    if (event is KeyRepeatEvent) {
      final k = event.logicalKey;
      if (k == LogicalKeyboardKey.arrowLeft ||
          k == LogicalKeyboardKey.arrowRight ||
          _globalKeyHandlers.containsKey(k)) {
        _bumpLocalTtlOnActivity();
        return true;
      }
      return false;
    }

    if (event is KeyDownEvent) {
      final k = event.logicalKey;

      // Global single-key handler (non-repeating)
      final handler = _globalKeyHandlers[k];
      if (handler != null) {
        // Preserve typing: allow Space in text fields.
        if (k == LogicalKeyboardKey.space && _isTextEditingFocused()) {
          return false;
        }
        handler();
        return true;
      }

      // Arrow handling (FAST/LOCAL)
      return _handleDown(k);
    }

    if (event is KeyUpEvent) return _handleUp(event.logicalKey);
    return false;
  }

  // ============================ Lifecycle ============================

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _stopRepeat();
    _clearLocalHandlers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

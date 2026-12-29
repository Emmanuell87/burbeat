// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

/// The open player on the whole screen: while nobody touches the mouse or
/// the keyboard, its controls get out of the way.
class ImmersiveModel extends ChangeNotifier {
  /// How long without touching anything until they hide.
  static const Duration rest = Duration(seconds: 3);

  /// Less than this (px) from where it rests doesn't count as the mouse
  /// moving: a knock on the desk, or Windows telling again where it is.
  static const double nudge = 3;

  bool _on = false;
  bool _hidden = false;
  int _held = 0;
  Offset? _mouse;
  Timer? _timer;

  /// Whether the open player has the whole screen.
  bool get isOn => _on;

  /// Whether its controls are out of the way.
  bool get isHidden => _hidden;

  /// Something else that keeps the controls (a menu, a dialog).
  bool Function()? isBusy;

  void setOn(bool value) {
    if (value == _on) return;
    _on = value;
    _hidden = false;
    _rest();
    notifyListeners();
  }

  /// The mouse is at [at].
  void mouseAt(Offset at) {
    final was = _mouse;
    if (was != null && (at - was).distance < nudge) return;
    _mouse = at;
    touched();
  }

  /// A click, the wheel, a key: the controls come back.
  void touched() {
    if (!_on) return;
    _rest();
    if (!_hidden) return;
    _hidden = false;
    notifyListeners();
  }

  /// A button held down, or a menu open: the controls stay until [release].
  void hold() {
    _held++;
    touched();
  }

  void release() {
    if (_held > 0) _held--;
    touched();
  }

  void _rest() {
    _timer?.cancel();
    _timer = _on ? Timer(rest, _hide) : null;
  }

  void _hide() {
    if (_held > 0 || (isBusy?.call() ?? false)) return _rest();
    _hidden = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

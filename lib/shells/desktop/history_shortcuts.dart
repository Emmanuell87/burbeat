// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../app/navigation/app_navigator.dart';

/// Desktop shortcuts for the navigation history, as in a browser:
/// Alt+Left / Alt+Right and the mouse's back/forward side buttons.
///
/// They act anywhere in the window, but only while [enabled] says so (the
/// shell turns them off with the player open or under a dialog).
class HistoryShortcuts extends StatefulWidget {
  const HistoryShortcuts({
    super.key,
    required this.enabled,
    required this.child,
  });

  /// Asked on every key or click: whether the history may move now.
  final bool Function() enabled;
  final Widget child;

  @override
  State<HistoryShortcuts> createState() => _HistoryShortcutsState();
}

class _HistoryShortcutsState extends State<HistoryShortcuts> {
  late final AppNavigator _nav = context.read<AppNavigator>();

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !HardwareKeyboard.instance.isAltPressed) {
      return false;
    }
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.arrowLeft &&
        key != LogicalKeyboardKey.arrowRight) {
      return false;
    }
    if (!mounted || !widget.enabled()) return false;
    key == LogicalKeyboardKey.arrowLeft ? _nav.back() : _nav.forward();
    return true;
  }

  void _onPointer(PointerEvent event) {
    if (event is! PointerDownEvent || !mounted || !widget.enabled()) return;
    if (event.buttons & kBackMouseButton != 0) {
      _nav.back();
    } else if (event.buttons & kForwardMouseButton != 0) {
      _nav.forward();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

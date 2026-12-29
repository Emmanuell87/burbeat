// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Development aid (debug builds only): F12 shows or hides the window's
/// logical size and pixel ratio at the top of the window, to check layouts
/// at the responsive limits. Hidden by default.
class DebugWindowSize extends StatefulWidget {
  const DebugWindowSize({super.key, required this.child});

  final Widget child;

  @override
  State<DebugWindowSize> createState() => _DebugWindowSizeState();
}

class _DebugWindowSizeState extends State<DebugWindowSize> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.f12) {
      return false;
    }
    setState(() => _visible = !_visible);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return widget.child;
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Stack(
      children: [
        widget.child,
        Positioned(
          left: 0,
          right: 0,
          top: 4,
          child: IgnorePointer(
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Text(
                    '${size.width.round()} × ${size.height.round()}'
                    '  (×${dpr.toStringAsFixed(2)})',
                    // Debug readout: fixed, outside the app's text scale.
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontFamily: 'monospace',
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

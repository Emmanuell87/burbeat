// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/form_factor.dart';

/// Development aid (debug builds on desktop only): F10 switches to a
/// preview of the phone layout, drawn in a phone-sized frame (390×844, with
/// room for the status bar and the gesture bar) scaled to fit the window.
/// F10 again goes back to the desktop layout.
class DebugPhonePreview extends StatefulWidget {
  const DebugPhonePreview({super.key, required this.child});

  final Widget child;

  static const Size phone = Size(390, 844);
  static const EdgeInsets _systemBars = EdgeInsets.only(top: 24, bottom: 16);

  @override
  State<DebugPhonePreview> createState() => _DebugPhonePreviewState();
}

class _DebugPhonePreviewState extends State<DebugPhonePreview> {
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
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.f10) {
      return false;
    }
    FormFactor.togglePreview();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (!FormFactor.isPreview) return widget.child;
    final media = MediaQuery.of(context);
    return ColoredBox(
      color: const Color(0xFF202024),
      child: Center(
        child: FittedBox(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SizedBox.fromSize(
                size: DebugPhonePreview.phone,
                child: MediaQuery(
                  data: media.copyWith(
                    size: DebugPhonePreview.phone,
                    padding: DebugPhonePreview._systemBars,
                    viewPadding: DebugPhonePreview._systemBars,
                  ),
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

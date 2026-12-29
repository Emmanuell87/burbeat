// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../l10n/language.dart';
import '../platform/app_window.dart';
import '../theme/custom_colors.dart';

/// An empty part of the app's top strip: the window is moved from it, a
/// double click maximizes it (or undoes it) and a right click opens the
/// window's own menu, as in any title bar. Nothing while the window isn't
/// the app's to draw ([AppWindow.hasStrip]).
///
/// Goes behind the strip's buttons, not around them: they would wait to see
/// whether a click is a double one.
class WindowDragArea extends StatelessWidget {
  const WindowDragArea({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: AppWindow.instance.hasStrip,
    builder: (_, on, _) => !on
        ? const SizedBox.expand()
        : GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart: (_) => windowManager.startDragging(),
            onDoubleTap: AppWindow.instance.toggleMaximized,
            onSecondaryTapUp: (_) => windowManager.popUpWindowMenu(),
          ),
  );
}

/// The window's buttons, over whatever the app shows ([child]): dialogs and
/// the open player too.
class WindowButtonsOver extends StatelessWidget {
  const WindowButtonsOver({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      child,
      Positioned(
        top: 0,
        right: 0,
        child: ValueListenableBuilder<bool>(
          valueListenable: AppWindow.instance.hasStrip,
          builder: (_, on, _) =>
              on ? const WindowButtons() : const SizedBox.shrink(),
        ),
      ),
    ],
  );
}

/// Minimize, maximize (or restore) and close, as Windows draws them.
class WindowButtons extends StatelessWidget {
  const WindowButtons({super.key});

  static const double width = 3 * AppWindow.stripButtonWidth;

  @override
  Widget build(BuildContext context) {
    final window = AppWindow.instance;
    return Material(
      type: MaterialType.transparency,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Button(
            label: tr.minimizeWindow,
            glyph: _Button.minimize,
            onTap: windowManager.minimize,
          ),
          ValueListenableBuilder<bool>(
            valueListenable: window.isMaximized,
            builder: (_, maximized, _) => _Button(
              label: maximized ? tr.restoreWindow : tr.maximizeWindow,
              glyph: maximized ? _Button.restore : _Button.maximize,
              onTap: window.toggleMaximized,
            ),
          ),
          _Button(
            label: tr.closeWindow,
            glyph: _Button.close,
            closes: true,
            onTap: windowManager.close,
          ),
        ],
      ),
    );
  }
}

class _Button extends StatefulWidget {
  const _Button({
    required this.label,
    required this.glyph,
    required this.onTap,
    this.closes = false,
  });

  // Windows' own icons for them.
  static const minimize = '\uE921';
  static const maximize = '\uE922';
  static const restore = '\uE923';
  static const close = '\uE8BB';

  final String label;
  final String glyph;
  final VoidCallback onTap;

  /// Red under the mouse.
  final bool closes;

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  bool _over = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final over = _over || _down;
    final fill = widget.closes ? const Color(0xFFC42B1C) : Colors.white;
    final strength = widget.closes ? (_down ? 0.8 : 1.0) : (_down ? 0.06 : 0.1);
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _over = true),
        onExit: (_) => setState(() => _over = _down = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          onTap: widget.onTap,
          child: Container(
            width: AppWindow.stripButtonWidth,
            height: AppWindow.stripHeight,
            alignment: Alignment.center,
            color: fill.withValues(alpha: over ? strength : 0),
            child: ExcludeSemantics(
              child: Text(
                widget.glyph,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  // Windows 11's; before it, the other.
                  fontFamily: 'Segoe Fluent Icons',
                  fontFamilyFallback: const ['Segoe MDL2 Assets'],
                  fontSize: 10,
                  height: 1,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

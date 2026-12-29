// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'keyboard_nudge_scope.dart';

class _NudgeLeftIntent extends Intent {
  const _NudgeLeftIntent({this.fast = false});

  final bool fast;
}

class _NudgeRightIntent extends Intent {
  const _NudgeRightIntent({this.fast = false});

  final bool fast;
}

/// Keyboard-enhanced wrapper for a slider-like control.
///
/// Binds:
/// - Arrow Left/Right → small step (`step`)
/// - Shift+Arrow Left/Right → fast step (`fastStep` or `step * 2`) when
///   [enableGlobalFastArrows] is true (registered at the nearest
///   [KeyboardNudgeScope]).
///
/// Focus semantics:
/// - Arms “local” arrow handlers on focus/pointer down; clears them on blur
///   and on tap outside. Ownership is tracked with a stable instance id.
///
/// Defensive behavior:
/// - Caches the nearest [KeyboardNudgeScopeState] in `didChangeDependencies`
///   (avoids ancestor lookups during `dispose` / gesture teardown).
class KeyboardSliderWrapper extends StatefulWidget {
  const KeyboardSliderWrapper({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.child,
    this.step = 0.05,
    this.fastStep,
    this.autofocus = false,
    this.enabled = true,
    this.enableGlobalFastArrows = false,
  });

  /// Current scalar value.
  final double value;

  /// Lower nudge bound.
  final double min;

  /// Upper nudge bound.
  final double max;

  /// Increment for Arrow Left/Right.
  final double step;

  /// Increment for Shift+Arrow. Falls back to `step * 2` when null.
  final double? fastStep;

  /// Whether the wrapped control requests focus initially.
  final bool autofocus;

  /// Master toggle for all keyboard behavior.
  final bool enabled;

  /// When true, registers Shift+Left/Right at the nearest [KeyboardNudgeScope].
  final bool enableGlobalFastArrows;

  /// Called with the clamped value after each nudge.
  final ValueChanged<double> onChanged;

  /// The focusable control to wrap (e.g., [Slider]).
  final Widget child;

  @override
  State<KeyboardSliderWrapper> createState() => _KeyboardSliderWrapperState();
}

class _KeyboardSliderWrapperState extends State<KeyboardSliderWrapper> {
  late final FocusNode _focusNode = FocusNode(debugLabel: 'KeyboardSlider');
  late final String _owner = 'KeyboardSliderWrapper#${identityHashCode(this)}';

  /// Cached scope; never look it up during `dispose` or gesture teardown.
  KeyboardNudgeScopeState? _scope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scope = KeyboardNudgeScope.maybeOf(context);
  }

  double _clamp(double v) => v.clamp(widget.min, widget.max);

  void _nudge(bool toRight, {required bool fast}) {
    if (!widget.enabled) return;

    final useFast = fast && widget.enableGlobalFastArrows;
    final dir = Directionality.of(context);
    final effectiveRight = (dir == TextDirection.rtl) ? !toRight : toRight;
    final step = useFast ? (widget.fastStep ?? widget.step * 2) : widget.step;
    final next = _clamp(widget.value + (effectiveRight ? step : -step));

    if (next != widget.value) widget.onChanged(next);
  }

  void _setGlobalArm(bool arm) {
    final scope = _scope;
    if (scope == null || !widget.enableGlobalFastArrows) return;
    if (arm) {
      scope.setFastHandlers(
        onLeft: () => _nudge(false, fast: true),
        onRight: () => _nudge(true, fast: true),
        from: '',
      );
    } else {
      scope.setFastHandlers(onLeft: null, onRight: null, from: '');
    }
  }

  void _setLocalArm() {
    final scope = _scope;
    if (scope == null) return;
    scope.setLocalHandlers(
      owner: _owner,
      onLeft: () => _nudge(false, fast: false),
      onRight: () => _nudge(true, fast: false),
      ttl: null, // tied to focus lifecycle
    );
  }

  void _clearLocalArm() {
    final scope = _scope;
    if (scope == null) return;
    scope.setLocalHandlers(owner: _owner, onLeft: null, onRight: null);
  }

  @override
  void initState() {
    super.initState();
    if (widget.enableGlobalFastArrows) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _setGlobalArm(true);
      });
    }
  }

  @override
  void didUpdateWidget(covariant KeyboardSliderWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enableGlobalFastArrows != widget.enableGlobalFastArrows) {
      _setGlobalArm(widget.enableGlobalFastArrows);
    }
  }

  @override
  void dispose() {
    _setGlobalArm(false);
    _clearLocalArm();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return _wrapInteractions(widget.child);
    }

    final shortcuts = <ShortcutActivator, Intent>{
      const SingleActivator(LogicalKeyboardKey.arrowLeft):
          const _NudgeLeftIntent(),
      const SingleActivator(LogicalKeyboardKey.arrowRight):
          const _NudgeRightIntent(),
      if (widget.enableGlobalFastArrows)
        const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true):
            const _NudgeLeftIntent(fast: true),
      if (widget.enableGlobalFastArrows)
        const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true):
            const _NudgeRightIntent(fast: true),
    };

    final actions = <Type, Action<Intent>>{
      _NudgeLeftIntent: CallbackAction<_NudgeLeftIntent>(
        onInvoke: (i) {
          _nudge(false, fast: i.fast);
          return null;
        },
      ),
      _NudgeRightIntent: CallbackAction<_NudgeRightIntent>(
        onInvoke: (i) {
          _nudge(true, fast: i.fast);
          return null;
        },
      ),
    };

    return FocusableActionDetector(
      focusNode: _focusNode,
      autofocus: widget.autofocus,
      mouseCursor: SystemMouseCursors.click,
      shortcuts: shortcuts,
      actions: actions,
      onShowHoverHighlight: (_) {},
      onShowFocusHighlight: (_) {},
      onFocusChange: (hasFocus) {
        if (hasFocus) {
          _setLocalArm();
        } else {
          _clearLocalArm();
        }
      },
      child: _wrapInteractions(widget.child),
    );
  }

  /// Requests focus on pointer down; clears ownership on tap outside.
  Widget _wrapInteractions(Widget child) {
    return TapRegion(
      onTapOutside: (_) {
        if (!mounted) return;
        if (_focusNode.hasFocus) _focusNode.unfocus();
        _clearLocalArm();
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          if (!mounted) return;
          FocusScope.of(context).requestFocus(_focusNode);
          _setLocalArm();
        },
        child: child,
      ),
    );
  }
}

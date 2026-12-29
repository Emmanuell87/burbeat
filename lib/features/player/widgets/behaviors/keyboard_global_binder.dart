// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// features/player/widgets/behaviors/keyboard_global_binder.dart
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../../../../core/utils/text_input_focus.dart';
import 'keyboard_nudge_scope.dart';

/// Binds global single-key handlers at the nearest [KeyboardNudgeScope].
///
/// Typical usage: Space (play/pause), "M" (mute), etc. Keys are non-repeating,
/// and handlers are attached on mount and cleaned up on dispose.
///
/// Safety:
/// - Caches the scope in `didChangeDependencies()`; no ancestor lookups in
///   `dispose()` or during gesture teardown.
/// - Re-applies bindings on updates (e.g., when [bindings] or [enabled] change).
class KeyboardGlobalBinder extends StatefulWidget {
  const KeyboardGlobalBinder({
    super.key,
    required this.bindings,
    this.enabled = true,
    this.ignoreSpaceWhileEditing = true,
    required this.child,
  });

  /// Map of keys to actions.
  ///
  /// Re-applied on widget updates. Existing keys are unbound before rebinding.
  final Map<LogicalKeyboardKey, VoidCallback> bindings;

  /// Master toggle for all bindings.
  final bool enabled;

  /// If true, Space is not captured while a text field is focused.
  /// (The scope already guards common cases; this flag allows per-usage control.)
  final bool ignoreSpaceWhileEditing;

  /// Wrapped subtree.
  final Widget child;

  @override
  State<KeyboardGlobalBinder> createState() => _KeyboardGlobalBinderState();
}

class _KeyboardGlobalBinderState extends State<KeyboardGlobalBinder> {
  KeyboardNudgeScopeState? _scope;
  Set<LogicalKeyboardKey> _appliedKeys = const <LogicalKeyboardKey>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scope = KeyboardNudgeScope.maybeOf(context);
    // Defer to next frame so the scope is fully mounted before applying.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _apply();
    });
  }

  @override
  void didUpdateWidget(covariant KeyboardGlobalBinder oldWidget) {
    super.didUpdateWidget(oldWidget);
    _apply();
  }

  @override
  void dispose() {
    final scope = _scope;
    if (scope != null && _appliedKeys.isNotEmpty) {
      for (final key in _appliedKeys) {
        scope.setGlobalKeyHandler(key: key, onPressed: null);
      }
    }
    _appliedKeys = const {};
    super.dispose();
  }

  bool _isEditingTextField() => isAnyTextFieldFocused;

  void _apply() {
    final scope = _scope;
    if (scope == null) return;

    // Clear previous bindings (idempotent).
    for (final key in _appliedKeys) {
      scope.setGlobalKeyHandler(key: key, onPressed: null);
    }
    _appliedKeys = const {};

    if (!widget.enabled || widget.bindings.isEmpty) return;

    // Wrap handlers with optional “ignore Space while editing” guard.
    void Function()? wrap(LogicalKeyboardKey key, VoidCallback handler) {
      if (widget.ignoreSpaceWhileEditing && key == LogicalKeyboardKey.space) {
        return () {
          if (_isEditingTextField()) return;
          handler();
        };
      }
      return handler;
    }

    widget.bindings.forEach((key, handler) {
      scope.setGlobalKeyHandler(key: key, onPressed: wrap(key, handler));
    });

    _appliedKeys = widget.bindings.keys.toSet();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

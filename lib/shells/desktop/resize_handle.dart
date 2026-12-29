// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Vertical divider that can be dragged horizontally to resize a panel.
///
/// Invisible at rest (the panels' own backgrounds separate them): a 2px
/// line fades in inside the wider hit area only while hovered or dragged.
/// Double-click calls [onReset].
///
/// When not [enabled] it keeps its width but ignores the pointer: no resize
/// cursor, no line, no drag.
class ResizeHandle extends StatefulWidget {
  const ResizeHandle({
    super.key,
    required this.onDragStart,
    required this.onDrag,
    this.onDragEnd,
    this.onReset,
    required this.activeColor,
    this.enabled = true,
  });

  /// Total width of the grab area (the line is centered in it).
  /// Same as the gap between panels, which is where handles live.
  static const double hitWidth = 8;

  final VoidCallback onDragStart;

  /// Horizontal pointer movement since the last update (logical px).
  final ValueChanged<double> onDrag;
  final VoidCallback? onDragEnd;
  final VoidCallback? onReset;
  final Color activeColor;
  final bool enabled;

  @override
  State<ResizeHandle> createState() => _ResizeHandleState();
}

class _ResizeHandleState extends State<ResizeHandle> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  void didUpdateWidget(covariant ResizeHandle oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Disabled mid-hover or mid-drag: the drag callbacks are gone, so no
    // end event will come to clear the highlight.
    if (!widget.enabled && (_hovered || _dragging)) {
      _hovered = false;
      _dragging = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    final active = enabled && (_hovered || _dragging);
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.resizeColumn : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: enabled
            ? (_) {
                setState(() => _dragging = true);
                widget.onDragStart();
              }
            : null,
        onHorizontalDragUpdate: enabled
            ? (d) => widget.onDrag(d.delta.dx)
            : null,
        onHorizontalDragEnd: enabled
            ? (_) {
                setState(() => _dragging = false);
                widget.onDragEnd?.call();
              }
            : null,
        onHorizontalDragCancel: enabled
            ? () => setState(() => _dragging = false)
            : null,
        onDoubleTap: enabled ? widget.onReset : null,
        child: SizedBox(
          width: ResizeHandle.hitWidth,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 2,
              color: active
                  ? widget.activeColor
                  : widget.activeColor.withValues(alpha: 0),
            ),
          ),
        ),
      ),
    );
  }
}

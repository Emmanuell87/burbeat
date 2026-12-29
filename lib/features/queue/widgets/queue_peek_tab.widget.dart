// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:burbeat/core/theme/custom_colors.dart';
import 'package:burbeat/core/theme/icon_sizes.dart';
import 'queue_view.widget.dart';

import '../../../core/l10n/language.dart';

/// Narrow tab on the window's right edge that stands in for the closed
/// queue. Clicking it opens the queue.
///
/// It sits flush against the window edge (rounded only toward the content),
/// so moving the mouse to the edge never leaves it.
///
/// On hover it grows a little toward the content (drawn over it, so the
/// layout doesn't shift) and shows a faded peek of the queue's left edge,
/// hinting at what it opens.
class QueuePeekTab extends StatefulWidget {
  const QueuePeekTab({
    super.key,
    required this.peekWidth,
    required this.onOpen,
    this.edgeWidth = 0,
  });

  /// Width reserved in the layout (and shown at rest).
  static const double restWidth = 24;

  /// Width while hovered; the extra is drawn over the content.
  static const double hoverWidth = 44;

  /// Same corner radius as the panels.
  static const double radius = 10;

  /// Width the peeked queue is laid out at (the queue's own width), so the
  /// peek matches what opens.
  final double peekWidth;
  final VoidCallback onOpen;

  /// Extra width on the right that covers the window's outer margin, so the
  /// tab reaches the edge.
  final double edgeWidth;

  @override
  State<QueuePeekTab> createState() => _QueuePeekTabState();
}

class _QueuePeekTabState extends State<QueuePeekTab> {
  static const _duration = Duration(milliseconds: 160);

  bool _hovered = false;

  /// The peek is only built once first hovered, then kept so it can fade
  /// out (and in again) without rebuilding the queue each time.
  bool _peekBuilt = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() {
        _hovered = true;
        _peekBuilt = true;
      }),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: tr.showQueue,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpen,
          child: AnimatedContainer(
            duration: _duration,
            curve: Curves.easeOut,
            width:
                (_hovered ? QueuePeekTab.hoverWidth : QueuePeekTab.restWidth) +
                widget.edgeWidth,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              // A narrow card like the panels; opaque so the grown tab
              // covers the content beneath it.
              color: Color.alphaBlend(
                colors.textPrimary.withValues(alpha: _hovered ? 0.06 : 0),
                colors.panel,
              ),
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(QueuePeekTab.radius),
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_peekBuilt)
                  AnimatedOpacity(
                    opacity: _hovered ? 0.35 : 0,
                    duration: _duration,
                    child: IgnorePointer(
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        minWidth: widget.peekWidth,
                        maxWidth: widget.peekWidth,
                        child: const QueueView(),
                      ),
                    ),
                  ),
                Center(
                  child: Icon(
                    LucideIcons.chevronLeft,
                    size: AppIconSize.action,
                    color: colors.textPrimary.withValues(
                      alpha: _hovered ? 1 : 0.7,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

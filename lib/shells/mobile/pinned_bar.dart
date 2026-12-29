// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';

import '../../core/theme/custom_colors.dart';

/// A bar that stays at the top of a scrolling page while what's above it
/// scrolls away, with a faint line under it once rows pass beneath.
class PinnedBar extends StatelessWidget {
  const PinnedBar({super.key, required this.child});

  final Widget child;

  static const _line = Color(0xFF1F1C24);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    // Runs on every scroll step; [child] is the same widget each time, so
    // only the box around it is redone.
    return SliverLayoutBuilder(
      builder: (context, constraints) => PinnedHeaderSliver(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.background,
            border: Border(
              bottom: BorderSide(
                color: constraints.scrollOffset > 0
                    ? _line
                    : Colors.transparent,
              ),
            ),
          ),
          // Its buttons' ripples show over the bar's color.
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}

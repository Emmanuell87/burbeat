// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:burbeat/core/theme/custom_colors.dart';
import 'package:burbeat/core/theme/icon_sizes.dart';

/// Circular icon button with a consistent, theme-aware style.
/// Use this everywhere you need a round control (play, next, etc.).
class CircularControlButton extends StatelessWidget {
  const CircularControlButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.dimension = 32,
    this.iconSize = AppIconSize.large,
    this.filled = false,
    this.backgroundColor,
    this.foregroundColor,
    this.tooltip,
    this.visualDensity = VisualDensity.compact,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final double dimension;
  final double iconSize;
  final bool filled;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final String? tooltip;
  final VisualDensity visualDensity;

  @override
  Widget build(BuildContext context) {
    final ext = Theme.of(context).extension<CustomColors>();
    final scheme = Theme.of(context).colorScheme;

    final bg =
        backgroundColor ??
        (filled ? (ext?.textPrimary ?? scheme.onSurface) : null);
    final fg =
        foregroundColor ??
        (filled
            ? (ext?.background ?? scheme.surface)
            : (ext?.textPrimary ?? scheme.onSurface));

    return SizedBox.square(
      dimension: dimension,
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon),
        iconSize: iconSize,
        onPressed: onPressed,
        visualDensity: visualDensity,
        style: IconButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          shape: const CircleBorder(),
          padding: EdgeInsets.zero,
        ),
      ),
    );
  }
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum PlayerBarSlot { left, center, right }

/// Lays out the player bar: now-playing (left), utilities (right) and the
/// playback controls truly centered between them.
///
/// Side blocks are measured first; the center gets all the room left between
/// them (so the progress slider never slides under a side block), capped by
/// [centerMaxFactor]. The left slot is optional.
class PlayerBarLayoutDelegate extends MultiChildLayoutDelegate {
  /// Gap kept between the center and each side block.
  static const double sideGap = 16;

  /// Share of the bar the left block may take: 200px at the 720px minimum
  /// window (≈27.8%), the same share at every width (picked by the user).
  static const double leftMaxFactor = 200 / 720;

  /// Narrower than this, the PC's utilities don't all fit beside the
  /// controls: the least used ones go under one "more" button.
  static const double allUtilitiesFrom = 900;

  /// Max width of the left block.
  static double leftMaxWidth(double barWidth) => barWidth * leftMaxFactor;

  /// Max share of the bar for the center: 55% at the 720px minimum window
  /// down to 40% maximized at 1920px (linear in between, clamped). Narrow
  /// windows need a bigger share for a usable progress slider.
  static double centerMaxFactor(double barWidth) {
    const minWindow = 720.0, maxWindow = 1920.0;
    final t = ((barWidth - minWindow) / (maxWindow - minWindow)).clamp(
      0.0,
      1.0,
    );
    return 0.55 + (0.40 - 0.55) * t;
  }

  @override
  void performLayout(Size size) {
    final left = hasChild(PlayerBarSlot.left)
        ? layoutChild(
            PlayerBarSlot.left,
            BoxConstraints.loose(Size(leftMaxWidth(size.width), size.height)),
          )
        : Size.zero;
    final right = layoutChild(
      PlayerBarSlot.right,
      BoxConstraints.loose(Size(size.width * 0.45, size.height)),
    );

    // Symmetric room so the center stays truly centered.
    final side = math.max(left.width, right.width) + sideGap;
    final centerW = (size.width - 2 * side).clamp(
      0.0,
      size.width * centerMaxFactor(size.width),
    );
    final center = layoutChild(
      PlayerBarSlot.center,
      BoxConstraints(
        minWidth: centerW,
        maxWidth: centerW,
        maxHeight: size.height,
      ),
    );

    if (hasChild(PlayerBarSlot.left)) {
      positionChild(
        PlayerBarSlot.left,
        Offset(0, (size.height - left.height) / 2),
      );
    }
    positionChild(
      PlayerBarSlot.right,
      Offset(size.width - right.width, (size.height - right.height) / 2),
    );
    positionChild(
      PlayerBarSlot.center,
      Offset((size.width - centerW) / 2, (size.height - center.height) / 2),
    );
  }

  @override
  bool shouldRelayout(covariant PlayerBarLayoutDelegate oldDelegate) => false;
}

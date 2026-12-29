// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum TopBarSlot { leading, search, trailing }

/// Lays out the app top bar: logo (leading), actions (trailing) and the
/// search field centered on the *window* (not on the room between them, which
/// is lopsided). On a narrow window it moves off the center, as little as it
/// needs, before it gets narrower.
///
/// The search width grows linearly from [searchMinWidth] at the 720px
/// minimum window to [searchMaxWidth] at 1920px (clamped outside), and never
/// reaches the side blocks.
class TopBarLayoutDelegate extends MultiChildLayoutDelegate {
  /// Gap kept between the search and each side block.
  static const double sideGap = 16;

  static const double searchMinWidth = 300;
  static const double searchMaxWidth = 460;

  /// Search width wanted for a bar this wide (before fitting the sides).
  static double searchWidthFor(double barWidth) {
    const minWindow = 720.0, maxWindow = 1920.0;
    final t = ((barWidth - minWindow) / (maxWindow - minWindow)).clamp(
      0.0,
      1.0,
    );
    return searchMinWidth + (searchMaxWidth - searchMinWidth) * t;
  }

  /// Whether a leading block this wide leaves the search its full width
  /// ([searchWidthFor]), in the center, on a bar this wide.
  static bool leadingFits(double barWidth, double leadingWidth) =>
      barWidth - 2 * (leadingWidth + sideGap) >= searchWidthFor(barWidth);

  @override
  void performLayout(Size size) {
    final loose = BoxConstraints.loose(size);
    final leading = layoutChild(TopBarSlot.leading, loose);
    final trailing = layoutChild(TopBarSlot.trailing, loose);

    final from = leading.width + sideGap;
    final to = size.width - trailing.width - sideGap;
    final searchW = math.min(
      searchWidthFor(size.width),
      math.max(0.0, to - from),
    );
    final search = layoutChild(
      TopBarSlot.search,
      BoxConstraints(
        minWidth: searchW,
        maxWidth: searchW,
        maxHeight: size.height,
      ),
    );

    positionChild(
      TopBarSlot.leading,
      Offset(0, (size.height - leading.height) / 2),
    );
    positionChild(
      TopBarSlot.trailing,
      Offset(size.width - trailing.width, (size.height - trailing.height) / 2),
    );
    positionChild(
      TopBarSlot.search,
      Offset(
        ((size.width - searchW) / 2).clamp(from, math.max(from, to - searchW)),
        (size.height - search.height) / 2,
      ),
    );
  }

  @override
  bool shouldRelayout(covariant TopBarLayoutDelegate oldDelegate) => false;
}

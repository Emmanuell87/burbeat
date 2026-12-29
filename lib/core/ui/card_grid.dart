// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

/// Columns and card width for a grid of cards (square cover + a text strip
/// of [textHeight]) shown in a box of [width] × [height].
///
/// - Cards are as big as possible while [rows] full rows still fit in
///   [height] (no row cut at the bottom of a short window), and never wider
///   than [maxCardWidth].
/// - [fillRow]: the columns share the whole width (cards shrink a bit below
///   that size so the row is always filled). Otherwise cards keep that size
///   and the room left over is returned as [leftover] (e.g. to center the
///   grid).
/// - Cards never get narrower than [minCardWidth]; in a box too short for
///   that, rows get cut instead.
({int columns, double cardWidth, double leftover}) cardGridFor(
  double width, {
  required double height,
  double textHeight = 52,
  double spacing = 12,
  int rows = 2,
  double maxCardWidth = 200,
  double minCardWidth = 100,
  bool fillRow = true,
}) {
  final fitRows = (height - spacing * (rows - 1)) / rows - textHeight;
  final cap = math.max(minCardWidth, math.min(maxCardWidth, fitRows));

  double rowWidth(int columns, double card) =>
      columns * card + spacing * (columns - 1);

  if (!fillRow) {
    // As many cards of exactly `cap` as fit (a single one may shrink).
    final columns = math.max(1, ((width + spacing) / (cap + spacing)).floor());
    final card = math.min(cap, width);
    return (
      columns: columns,
      cardWidth: card,
      leftover: math.max(0.0, width - rowWidth(columns, card)),
    );
  }

  double cardWidthFor(int columns) =>
      math.max(0.0, (width - spacing * (columns - 1)) / columns);

  // Fewest columns whose cards stay within the cap.
  var columns = math.max(1, ((width + spacing) / (cap + spacing)).ceil());
  if (cardWidthFor(columns) < minCardWidth) {
    columns = math.max(
      1,
      ((width + spacing) / (minCardWidth + spacing)).floor(),
    );
  }
  return (columns: columns, cardWidth: cardWidthFor(columns), leftover: 0.0);
}

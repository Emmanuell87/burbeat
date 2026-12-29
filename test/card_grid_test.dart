// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/ui/card_grid.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Rows of a grid this tall that are fully visible.
  int fullRows(double height, double cardWidth) =>
      ((height + 12) / (cardWidth + 52 + 12)).floor();

  test('minimum window with the queue open: 3 x 2 without cuts', () {
    // 328 wide, ~364 tall: two rows need cards <= 124.
    final g = cardGridFor(328, height: 364);
    expect(g.columns, 3);
    expect(g.cardWidth, closeTo(101.33, 0.01));
    expect(fullRows(364, g.cardWidth), greaterThanOrEqualTo(2));
  });

  test('a tall window is capped by the max card width', () {
    final g = cardGridFor(1200, height: 900);
    expect(g.cardWidth, lessThanOrEqualTo(200));
    expect(g.columns, 6);
  });

  test('columns always fill the row and two rows always fit', () {
    for (final (w, h) in [
      (328.0, 364.0),
      (466.0, 364.0),
      (700.0, 500.0),
      (1000.0, 700.0),
      (1600.0, 900.0),
    ]) {
      final g = cardGridFor(w, height: h);
      expect(
        g.columns * g.cardWidth + (g.columns - 1) * 12,
        closeTo(w, 0.001),
        reason: 'at $w x $h',
      );
      expect(fullRows(h, g.cardWidth), greaterThanOrEqualTo(2));
      expect(g.cardWidth, greaterThanOrEqualTo(100), reason: 'at $w x $h');
    }
  });

  test('a box too short keeps cards at their minimum (rows get cut)', () {
    final g = cardGridFor(328, height: 150);
    expect(g.cardWidth, greaterThanOrEqualTo(100));
    expect(g.columns, 3);
  });

  test('never fewer than one column', () {
    final g = cardGridFor(80, height: 400);
    expect(g.columns, 1);
    expect(g.cardWidth, 80);
  });

  group('without filling the row', () {
    test('minimum window with the queue open: 2 x 2 of 124', () {
      final g = cardGridFor(328, height: 364, fillRow: false);
      expect(g.columns, 2);
      expect(g.cardWidth, 124);
      // 328 - (2 x 124 + 12) = 68 left over, to center the grid.
      expect(g.leftover, 68);
      expect(fullRows(364, g.cardWidth), 2);
    });

    test('cards keep the max size on a tall window', () {
      final g = cardGridFor(1000, height: 900, fillRow: false);
      expect(g.cardWidth, 200);
      expect(g.columns, 4); // 4 x 200 + 3 x 12 = 836
      expect(g.leftover, 164);
    });

    test('a single card narrower than the box shrinks to fit', () {
      final g = cardGridFor(90, height: 900, fillRow: false);
      expect(g.columns, 1);
      expect(g.cardWidth, 90);
      expect(g.leftover, 0);
    });
  });
}

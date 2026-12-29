// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/features/player/utils/artwork_palette.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

void main() {
  // Colors close to the "Blue Door" cover.
  const beigeWall = 0xFFE9DCC4;
  const offWhite = 0xFFF4EFE6;
  const brickSofa = 0xFFB4583A;
  const denim = 0xFF3D5A87;

  Hct hct(Color c) => Hct.fromInt(c.toARGB32());

  test('a small vivid object beats a large washed-out wall', () {
    final p = ArtworkPalette.fromColorCounts({
      beigeWall: 6000,
      offWhite: 2500,
      brickSofa: 500, // ~5% of the cover
      denim: 300,
    });

    // Background hue follows the sofa (orange/red), not the beige wall.
    final sofaHue = Hct.fromInt(brickSofa).hue;
    expect((hct(p.background).hue - sofaHue).abs(), lessThan(15));
    // Deep background, light text: readable.
    expect(hct(p.background).tone, closeTo(ArtworkPalette.bgTone, 2));
    expect(hct(p.foreground).tone, greaterThan(90));
  });

  test('specks below the minimum share are ignored', () {
    final p = ArtworkPalette.fromColorCounts({
      beigeWall: 9950,
      brickSofa: 50, // 0.5% — a speck
    });
    final wallHue = Hct.fromInt(beigeWall).hue;
    expect((hct(p.background).hue - wallHue).abs(), lessThan(15));
  });

  test('greyscale covers get a dark neutral background', () {
    final p = ArtworkPalette.fromColorCounts({
      0xFF202020: 5000,
      0xFFEEEEEE: 5000,
    });
    expect(hct(p.background).chroma, lessThan(8));
    expect(hct(p.background).tone, lessThan(30));
  });

  test('vivid covers keep a vivid background (no washed-out cap)', () {
    // Neon pink-red, like Room Nine "V".
    final p = ArtworkPalette.fromColorCounts({
      0xFF7FA9D6: 6000, // pale sky blue
      0xFFE8204A: 1500, // neon red
    });
    final bg = hct(p.background);
    expect((bg.hue - Hct.fromInt(0xFFE8204A).hue).abs(), lessThan(15));
    expect(bg.chroma, greaterThan(45), reason: 'background looks muted');
    expect(bg.chroma, lessThanOrEqualTo(ArtworkPalette.bgMaxChroma + 1));
  });

  test('background tone is configurable', () {
    final p = ArtworkPalette.fromColorCounts({brickSofa: 1}, bgTone: 36);
    expect(hct(p.background).tone, closeTo(36, 2));
  });
}

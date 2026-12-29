// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

/// Player colors derived from a cover, Spotify-style: the most *colorful*
/// meaningful color of the artwork (not the one covering the most area),
/// deepened into a dark background with light text.
class ArtworkPalette {
  const ArtworkPalette({
    required this.background,
    required this.foreground,
    required this.accent,
  });

  final Color background;
  final Color foreground;
  final Color accent;

  /// Tuning (HCT: hue 0–360, chroma ≈ colorfulness, tone 0–100 lightness).
  /// The background keeps the source's colorfulness (vivid, like Spotify)
  /// and only fixes its lightness, dark enough for light text.
  static const double bgTone = 30;

  /// Safety cap for extreme neon sources; normal covers stay below it.
  static const double bgMaxChroma = 90;
  static const double accentTone = 80;
  static const double fgTone = 95;

  /// Colors below this chroma read as greys/beiges/whites.
  static const double minChroma = 12;

  /// Ignore specks: a color must cover at least this share of the cover.
  static const double minShare = 0.01;

  /// Loads [path], reduces it to ~112px and builds the palette.
  static Future<ArtworkPalette> fromFile(
    String path, {
    double bgTone = bgTone,
  }) async {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 112,
      targetHeight: 112,
    );
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (data == null) throw StateError('Could not read pixels of $path');

    final pixels = <int>[];
    for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
      final a = data.getUint8(i + 3);
      if (a < 255) continue; // skip transparency
      final r = data.getUint8(i);
      final g = data.getUint8(i + 1);
      final b = data.getUint8(i + 2);
      pixels.add(0xFF000000 | (r << 16) | (g << 8) | b);
    }
    final result = await QuantizerCelebi().quantize(pixels, 64);
    return fromColorCounts(result.colorToCount, bgTone: bgTone);
  }

  /// Picks the source color from quantized `ARGB → pixel count` and builds
  /// the palette. Pure, so it can be unit tested.
  static ArtworkPalette fromColorCounts(
    Map<int, int> colorToCount, {
    double bgTone = bgTone,
  }) {
    final total = colorToCount.values.fold<int>(0, (a, b) => a + b);
    if (total == 0) return _neutral(0, bgTone);

    Hct? best;
    var bestScore = -1.0;
    Hct? mostCommon;
    var mostCommonCount = -1;

    colorToCount.forEach((argb, count) {
      final hct = Hct.fromInt(argb);
      if (count > mostCommonCount) {
        mostCommon = hct;
        mostCommonCount = count;
      }
      final share = count / total;
      if (share < minShare || hct.chroma < minChroma) return;
      // Colorfulness dominates; area only nudges (4th root) so a small but
      // vivid object beats a large washed-out wall.
      final score = hct.chroma * math.pow(share, 0.25);
      if (score > bestScore) {
        best = hct;
        bestScore = score;
      }
    });

    final source = best;
    if (source == null) return _neutral(mostCommon?.hue ?? 0, bgTone);

    return ArtworkPalette(
      background: _color(
        source.hue,
        math.min(source.chroma, bgMaxChroma),
        bgTone,
      ),
      foreground: _color(source.hue, math.min(source.chroma, 6), fgTone),
      accent: _color(
        source.hue,
        source.chroma.clamp(32.0, 64.0).toDouble(),
        accentTone,
      ),
    );
  }

  /// Greyscale covers: dark neutral background, faintly tinted.
  static ArtworkPalette _neutral(double hue, double bgTone) => ArtworkPalette(
    background: _color(hue, 4, bgTone - 4),
    foreground: _color(hue, 2, fgTone),
    accent: _color(hue, 4, accentTone + 10),
  );

  static Color _color(double hue, double chroma, double tone) =>
      Color(Hct.from(hue, chroma, tone).toInt());
}

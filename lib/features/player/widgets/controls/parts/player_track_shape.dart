// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of '../player_controls.widget.dart';

/// Rounded slider track with two extras used by the player sliders:
///
/// - [horizontalInset]: space between the slider's edges and the track.
///   Null keeps Flutter's default (the overlay radius). Doing it here (not
///   with SliderThemeData.padding) keeps every geometry query — hover
///   position, hover time — on the exact rect that is painted.
/// - Hover preview (Spotify-style): while [hoverFraction] is set, the part
///   of the track between the thumb and the cursor is painted lighter, so
///   you can see where a click would jump to.
class _PlayerTrackShape extends RoundedRectSliderTrackShape {
  const _PlayerTrackShape({
    this.horizontalInset,
    this.hoverFraction,
    this.hoverColor,
  });

  final double? horizontalInset;

  /// Cursor position along the track, 0–1. Null = not hovering.
  final double? hoverFraction;
  final Color? hoverColor;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final inset = horizontalInset;
    if (inset == null) {
      return super.getPreferredRect(
        parentBox: parentBox,
        offset: offset,
        sliderTheme: sliderTheme,
        isEnabled: isEnabled,
        isDiscrete: isDiscrete,
      );
    }
    final trackHeight = sliderTheme.trackHeight ?? 4;
    final top = offset.dy + (parentBox.size.height - trackHeight) / 2;
    final width = math.max(0.0, parentBox.size.width - 2 * inset);
    return Rect.fromLTWH(offset.dx + inset, top, width, trackHeight);
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    // Flutter's default draws the played part 2px thicker; keep one even
    // thickness like Spotify.
    double additionalActiveTrackHeight = 0,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );

    final fraction = hoverFraction;
    final color = hoverColor;
    if (fraction == null || color == null) return;

    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final hoverX = track.left + track.width * fraction.clamp(0.0, 1.0);
    // Only ahead of the playhead (the part a click would skip to).
    if (hoverX <= thumbCenter.dx) return;

    final radius = Radius.circular(track.height / 2);
    context.canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        thumbCenter.dx,
        track.top,
        hoverX,
        track.bottom,
        topRight: radius,
        bottomRight: radius,
      ),
      Paint()..color = color,
    );
  }
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of '../player_controls.widget.dart';

/// Thumb shape that stays hidden until interaction (hover/drag),
/// keeping the slider visually clean when idle.
class _DisappearingThumbShape extends SliderComponentShape {
  const _DisappearingThumbShape({
    required this.radius,
    required this.visible,
    required this.color,
  });

  final double radius;
  final bool visible;
  final Color color;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      Size.fromRadius(radius);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    if (!visible) return;
    final canvas = context.canvas;
    final paint = Paint()..color = color;
    canvas.drawCircle(center, radius, paint);
  }
}

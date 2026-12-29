// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of '../player_controls.widget.dart';

/// Reusable themed wrapper for sliders used in the player.
/// Centralizes visual style (track, thumb, overlay, cursor) so both
/// progress (time) and volume sliders look identical.
///
/// Pass [highlight] from outside to reflect hover/drag state.
class _StyledSliderTheme extends StatelessWidget {
  const _StyledSliderTheme({
    required this.colors,
    required this.highlight,
    this.thumbRadius = 7,
    this.trackInset,
    this.hoverFraction,
    this.glow = true,
    required this.child,
  });

  final CustomColors colors;
  final bool highlight;
  final double thumbRadius;

  /// Horizontal space between the slider's edges and its track. Null keeps
  /// Flutter's default (the overlay radius, 12px here), which leaves a
  /// visible gap next to adjacent labels.
  final double? trackInset;

  /// Cursor position along the track (0–1) for the hover preview fill;
  /// null when not hovering.
  final double? hoverFraction;

  /// The halo around the thumb, with the mouse over it.
  final bool glow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final base = SliderTheme.of(context);
    return SliderTheme(
      data: base.copyWith(
        trackHeight: 4,
        trackShape: _PlayerTrackShape(
          horizontalInset: trackInset,
          hoverFraction: hoverFraction,
          hoverColor: colors.textPrimary.withValues(alpha: 0.45),
        ),
        thumbShape: _DisappearingThumbShape(
          radius: thumbRadius,
          visible: highlight,
          color: colors.textPrimary,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
        activeTrackColor: highlight ? colors.brand : colors.textPrimary,
        inactiveTrackColor: colors.textSecondary.withValues(alpha: 0.40),
        overlayColor: highlight && glow
            ? colors.brand.withValues(alpha: 0.16)
            : Colors.transparent,
        mouseCursor: WidgetStateProperty.resolveWith<MouseCursor>(
          (states) =>
              highlight ? SystemMouseCursors.click : SystemMouseCursors.basic,
        ),
      ),
      child: child,
    );
  }
}

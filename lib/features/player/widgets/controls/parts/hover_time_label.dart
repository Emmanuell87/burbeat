// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of '../player_controls.widget.dart';

/// Floating time shown above the progress track while hovering it, styled
/// like Spotify's: a small dark rounded pill with light text.
///
/// [sizeOf] measures it with the same values used to paint it, so callers
/// can center it on the cursor.
class _HoverTimeLabel extends StatelessWidget {
  const _HoverTimeLabel(this.text);

  final String text;

  static const _hPad = 6.0;
  static const _vPad = 3.0;
  static const _radius = 4.0;
  static const _background = Color(0xFF282828);

  static const TextStyle _style = TextStyle(
    fontSize: AppTextSize.meta,
    height: 1.0,
    fontWeight: FontWeight.w600,
    color: Colors.white,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Total size of the pill for [text].
  static Size sizeOf(String text) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: _style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return Size(tp.width + 2 * _hPad, tp.height + 2 * _vPad);
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _background,
        borderRadius: BorderRadius.circular(_radius),
        boxShadow: const [
          BoxShadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _hPad, vertical: _vPad),
        child: Text(text, style: _style, maxLines: 1),
      ),
    );
  }
}

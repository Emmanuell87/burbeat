// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';

import '../utils/artwork_palette.dart';

/// Works out a dark color from the artwork at [artPath] (once per artwork
/// and [tone]) and builds with it, fading between colors; [fallback] until
/// it's ready, without artwork, or if it can't be read (e.g. a URL).
class ArtworkTint extends StatefulWidget {
  const ArtworkTint({
    super.key,
    required this.artPath,
    required this.fallback,
    required this.builder,
    this.tone = 22,
  });

  final String? artPath;
  final Color fallback;
  final Widget Function(Color color) builder;

  /// Lightness of the color (HCT tone, 0–100). The player's background uses
  /// 30; things that sit over lists go darker.
  final double tone;

  @override
  State<ArtworkTint> createState() => _ArtworkTintState();
}

class _ArtworkTintState extends State<ArtworkTint> {
  static final _cache = <String, Color>{};

  Color? _color;
  String? _for;

  String? get _key =>
      widget.artPath == null ? null : '${widget.artPath}|${widget.tone}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ArtworkTint old) {
    super.didUpdateWidget(old);
    if (old.artPath != widget.artPath || old.tone != widget.tone) _load();
  }

  /// Called before a build (init, new widget): sets the color directly.
  void _load() {
    final key = _key;
    _for = key;
    _color = key == null ? null : _cache[key];
    if (key != null && _color == null) _compute(widget.artPath!, key);
  }

  Future<void> _compute(String path, String key) async {
    try {
      final palette = await ArtworkPalette.fromFile(path, bgTone: widget.tone);
      _cache[key] = palette.background;
      if (mounted && _for == key) {
        setState(() => _color = palette.background);
      }
    } catch (_) {
      if (mounted && _for == key) setState(() => _color = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: _color ?? widget.fallback),
      duration: const Duration(milliseconds: 300),
      builder: (_, c, _) => widget.builder(c ?? widget.fallback),
    );
  }
}

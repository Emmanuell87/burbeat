// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:burbeat/core/models/playlist.dart';
import 'package:burbeat/core/theme/icon_sizes.dart';

/// Playlist cover built from its songs' artwork:
/// - 4+ distinct artworks → 2×2 mosaic of the first four;
/// - 1–3 → the first artwork alone (a mosaic would repeat images);
/// - none (empty playlist or no artwork) → [fallbackColor] with an icon.
///
/// Fills its parent; artwork that fails to load falls back to
/// [fallbackColor] for that tile only.
class PlaylistCover extends StatelessWidget {
  const PlaylistCover({
    super.key,
    required this.art,
    required this.fallbackColor,
  });

  final List<String> art;
  final Color fallbackColor;

  @override
  Widget build(BuildContext context) {
    if (art.isEmpty) {
      return ColoredBox(
        color: fallbackColor,
        child: const Center(
          child: Icon(
            LucideIcons.squareLibrary,
            color: Colors.white,
            size: AppIconSize.artLarge,
          ),
        ),
      );
    }
    if (art.length < Playlist.maxCoverArt) {
      return _ArtImage(source: art.first, fallbackColor: fallbackColor);
    }
    return Column(
      children: [
        for (final row in [art.sublist(0, 2), art.sublist(2, 4)])
          Expanded(
            child: Row(
              children: [
                for (final src in row)
                  Expanded(
                    child: _ArtImage(source: src, fallbackColor: fallbackColor),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ArtImage extends StatelessWidget {
  const _ArtImage({required this.source, required this.fallbackColor});

  final String source;
  final Color fallbackColor;

  @override
  Widget build(BuildContext context) {
    Widget fallback(BuildContext _, Object _, StackTrace? _) =>
        ColoredBox(color: fallbackColor);

    final isUrl = source.startsWith('http://') || source.startsWith('https://');
    return SizedBox.expand(
      child: isUrl
          ? Image.network(
              source,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: fallback,
            )
          : Image.file(
              File(source),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: fallback,
            ),
    );
  }
}

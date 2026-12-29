// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import 'package:burbeat/features/player/state/artwork_panel.model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/core/platform/app_window.dart';
import 'package:burbeat/core/theme/custom_colors.dart';
import 'package:burbeat/core/ui/window_strip.dart';
import 'package:burbeat/features/player/utils/artwork_palette.dart';
import 'package:burbeat/features/player/widgets/player_view/immersive_scope.widget.dart';
import 'package:burbeat/features/player/widgets/player_view/parts/player_top_bar.dart';
import 'package:burbeat/features/player/widgets/lyrics_view.dart';

export 'package:burbeat/features/player/widgets/player_view/parts/player_top_bar.dart'
    show PlayerMenuActions;

/// Artwork pane shown when the player is expanded.
///
/// Shows album artwork by default; tap the microphone button to switch to
/// synced lyrics (fetched from LRCLib). Derives a vibrant background color
/// from the artwork, cached by song id.
class ArtworkPane extends StatefulWidget {
  const ArtworkPane({
    super.key,
    required this.menuActions,
    this.coveredRight = 0,
  });

  /// Song actions for the top-right menu.
  final PlayerMenuActions menuActions;

  /// How much of its right side something else covers: the buttons keep off
  /// it.
  final double coveredRight;

  @override
  State<ArtworkPane> createState() => _ArtworkPaneState();
}

class _ArtworkPaneState extends State<ArtworkPane> {
  static final Map<String, (Color bg, Color fg, Color accent)> _colorCache = {};

  // Background palette. The first entry is the default (vibrant, dark —
  // chosen 2026-11-20). The others stay selectable from a debug-only chip
  // while the user evaluates them across many covers; drop the chip and the
  // losing entries once one is settled.
  // A null variant = our own Spotify-like palette (ArtworkPalette) at the
  // given background tone (0 = black, 100 = white).
  static const _palettes = <(DynamicSchemeVariant?, Brightness, double)>[
    (DynamicSchemeVariant.vibrant, Brightness.dark, 0),
    (null, Brightness.dark, 26),
    (null, Brightness.dark, 30),
    (null, Brightness.dark, 36),
    (DynamicSchemeVariant.fidelity, Brightness.dark, 0),
    (DynamicSchemeVariant.tonalSpot, Brightness.light, 0),
  ];
  static int _paletteIdx = 0;

  String get _paletteLabel {
    final (v, b, tone) = _palettes[_paletteIdx];
    final name = v == null
        ? 'custom · tono ${tone.round()}'
        : '${v.name} · ${b.name}';
    return '${_paletteIdx + 1}/${_palettes.length} · $name';
  }

  void _nextPalette() {
    setState(() => _paletteIdx = (_paletteIdx + 1) % _palettes.length);
    _lastSongId = null; // force recompute for the current song
    _maybeUpdateBg();
  }

  String? _lastArtPathForEvict;
  Color? _vibrantBg;
  Color? _lyricsFg;
  Color? _lyricsAccent;
  String? _lastSongId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeUpdateBg();
  }

  @override
  void didUpdateWidget(covariant ArtworkPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeUpdateBg();
  }

  Future<void> _maybeUpdateBg() async {
    final state = context.read<PlayerStateModel>();
    final artPath = state.backgroundUrl;
    final songId = state.id;

    if (artPath == null || artPath.isEmpty || songId == null) return;
    if (songId == _lastSongId) return;
    _lastSongId = songId;

    if (_lastArtPathForEvict != null && _lastArtPathForEvict != artPath) {
      PaintingBinding.instance.imageCache.evict(
        FileImage(File(_lastArtPathForEvict!)),
      );
    }
    _lastArtPathForEvict = artPath;

    final cacheKey = '$songId|$_paletteIdx';
    if (_colorCache.containsKey(cacheKey)) {
      final cached = _colorCache[cacheKey]!;
      if (mounted) {
        setState(() {
          _vibrantBg = cached.$1;
          _lyricsFg = cached.$2;
          _lyricsAccent = cached.$3;
        });
      }
      return;
    }

    try {
      final provider = ResizeImage(
        FileImage(File(artPath)),
        width: 200,
        height: 200,
      );
      final (variant, brightness, tone) = _palettes[_paletteIdx];
      final Color bg, fg, accent;
      if (variant == null) {
        final palette = await ArtworkPalette.fromFile(artPath, bgTone: tone);
        bg = palette.background;
        fg = palette.foreground;
        accent = palette.accent;
      } else {
        final scheme = await ColorScheme.fromImageProvider(
          provider: provider,
          dynamicSchemeVariant: variant,
          brightness: brightness,
        );
        bg = scheme.primaryContainer;
        fg = scheme.onPrimaryContainer;
        accent = scheme.primary;
      }
      _colorCache[cacheKey] = (bg, fg, accent);
      if (mounted) {
        setState(() {
          _vibrantBg = bg;
          _lyricsFg = fg;
          _lyricsAccent = accent;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _vibrantBg = Colors.black;
          _lyricsFg = Colors.white;
          _lyricsAccent = Colors.white;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final state = context.watch<PlayerStateModel>();
    final showLyrics = context.watch<ArtworkPanelModel>().showLyrics;
    final bg = _vibrantBg ?? colors.background;
    final contrast = bg.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    final fg = _lyricsFg ?? contrast;

    return Container(
      color: bg,
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: showLyrics
                  ? LyricsView(
                      key: const ValueKey('lyrics'),
                      // White on the (dark) cover color, like the phone:
                      // text tinted like the background had poor contrast.
                      fg: contrast,
                      accent: contrast,
                      fade: bg.computeLuminance() < 0.5 ? Colors.black : bg,
                    )
                  : _ArtworkView(
                      key: const ValueKey('artwork'),
                      state: state,
                      colors: colors,
                      bg: bg,
                    ),
            ),
          ),
          if (kDebugMode)
            Positioned(
              top: 16,
              left: 16,
              child: ActionChip(
                mouseCursor: WidgetStateMouseCursor.clickable,
                // Debug-only palette comparison — see _palettes.
                label: Text(_paletteLabel),
                avatar: const Icon(Icons.palette_outlined, size: 18),
                onPressed: _nextPalette,
              ),
            ),
          // The window's title bar, while there's one: the buttons on it, off
          // the window's own.
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: AppWindow.stripHeight,
            child: WindowDragArea(),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: AppWindow.instance.hasStrip,
            builder: (_, strip, child) => Positioned(
              top: strip ? 0 : 12,
              height: strip ? AppWindow.stripHeight : null,
              right: strip && widget.coveredRight > 0
                  ? WindowButtons.width + 4
                  : 12 + widget.coveredRight,
              child: child!,
            ),
            child: ImmersiveFade(
              child: PlayerTopBar(
                fg: fg,
                accent: _lyricsAccent ?? contrast,
                actions: widget.menuActions,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Artwork sub-view ─────────────────────────────────────────────────────────

class _ArtworkView extends StatelessWidget {
  final PlayerStateModel state;
  final CustomColors colors;
  final Color bg;

  const _ArtworkView({
    super.key,
    required this.state,
    required this.colors,
    required this.bg,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Height is the limit: at most 60% (20% margin above and below).
          // Width follows the image's own aspect ratio, up to 90% of the
          // pane, so 16:9 thumbnails use the same height as square covers
          // instead of shrinking into a square box.
          final maxW = constraints.maxWidth * 0.90;
          final maxH = constraints.maxHeight * 0.60;
          final maxSide = math.min(maxW, maxH); // placeholder (no artwork)
          const radius = 12.0;

          Color outlineFor(Color background) =>
              background.computeLuminance() > 0.5
              ? Colors.black.withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.18);

          return ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x59000000),
                    blurRadius: 28,
                    offset: Offset(0, 12),
                  ),
                ],
                border: Border.all(color: outlineFor(bg), width: 1),
              ),
              child: state.backgroundUrl != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(radius),
                      child: Builder(
                        builder: (context) {
                          final dpr = MediaQuery.of(context).devicePixelRatio;
                          // Decode at the displayed height; the width
                          // follows the aspect ratio. Without explicit
                          // width/height the image takes the largest size
                          // that fits maxW × maxH keeping its proportions.
                          final targetH = (maxH * dpr)
                              .clamp(512.0, 2048.0)
                              .round();
                          return Image.file(
                            File(state.backgroundUrl!),
                            key: ValueKey(state.backgroundUrl),
                            fit: BoxFit.contain,
                            cacheHeight: targetH,
                            filterQuality: FilterQuality.medium,
                          );
                        },
                      ),
                    )
                  : SizedBox.square(
                      dimension: maxSide,
                      child: Center(
                        child: Icon(
                          LucideIcons.eighthNotes,
                          size: maxSide * 0.6,
                          color: colors.textSecondary.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }
}

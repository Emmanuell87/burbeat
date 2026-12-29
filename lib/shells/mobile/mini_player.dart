// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/language.dart';
import '../../core/theme/custom_colors.dart';
import '../../core/theme/icon_sizes.dart';
import '../../core/theme/text_styles.dart';
import '../../core/ui/marquee_text.dart';
import '../../features/player/state/player_state.model.dart';
import '../../features/player/widgets/artwork_tint.dart';
import '../../features/player/widgets/loading_ring.dart';
import '../../features/queue/state/queue_state.model.dart';
import '../../features/remote/state/remote_control.dart';
import '../../features/remote/widgets/devices_button.dart';
import 'player/player_parts.dart' show playerAccent;

/// The song playing, floating above the bottom tabs: artwork, title and
/// artist, play / pause and a thin progress line. Tapping it or swiping it
/// up opens the player.
///
/// Its color comes from the artwork, like the player's background, a bit
/// darker so it sits quietly over the lists.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, required this.onOpen});

  static const double height = 56;

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final player = context.watch<PlayerStateModel>();
    final art = player.backgroundUrl;

    // Darker than the player (tone 30): it sits over lists.
    return ArtworkTint(
      artPath: art,
      fallback: colors.panel,
      builder: (bg) => _SwipeUp(
        onSwipe: onOpen,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: onOpen,
            child: SizedBox(
              height: height,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 6, 0),
                    child: Row(
                      children: [
                        _Thumb(path: art, colors: colors),
                        const SizedBox(width: 12),
                        Expanded(child: _Titles(player: player)),
                        IconButton(
                          tooltip: player.isPlaying ? tr.pause : tr.play,
                          onPressed: () => player.playOrPause(),
                          icon: LoadingRing(
                            size: AppIconSize.large + 12,
                            color: Colors.white,
                            child: Icon(
                              player.isPlaying ? Icons.pause : Icons.play_arrow,
                              size: AppIconSize.large,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 0,
                    child: _ProgressLine(player: player),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mini player of the side panel, in landscape: artwork, title and
/// artist, the progress line, and previous, play / pause and next under it.
/// Opens the player like [MiniPlayer].
class MiniPlayerCard extends StatelessWidget {
  const MiniPlayerCard({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final player = context.watch<PlayerStateModel>();
    final queue = context.read<QueueStateModel>();
    final art = player.backgroundUrl;

    Widget button(String tooltip, IconData icon, VoidCallback onPressed) =>
        IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, size: AppIconSize.large, color: Colors.white),
        );

    return ArtworkTint(
      artPath: art,
      fallback: colors.surface,
      builder: (bg) => _SwipeUp(
        onSwipe: onOpen,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _Thumb(path: art, colors: colors),
                      const SizedBox(width: 10),
                      Expanded(child: _Titles(player: player)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _ProgressLine(player: player),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      button(
                        tr.previous,
                        Icons.skip_previous_rounded,
                        queue.previous,
                      ),
                      button(
                        player.isPlaying ? tr.pause : tr.play,
                        player.isPlaying ? Icons.pause : Icons.play_arrow,
                        () => player.playOrPause(),
                      ),
                      button(tr.next, Icons.skip_next_rounded, queue.next),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Calls [onSwipe] when [child] is swiped up: far enough or fast enough.
class _SwipeUp extends StatefulWidget {
  const _SwipeUp({required this.onSwipe, required this.child});

  final VoidCallback onSwipe;
  final Widget child;

  @override
  State<_SwipeUp> createState() => _SwipeUpState();
}

class _SwipeUpState extends State<_SwipeUp> {
  static const double _distance = 24;
  static const double _velocity = 300;

  /// How far up this swipe went (px).
  double _up = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onVerticalDragStart: (_) => _up = 0,
      onVerticalDragUpdate: (d) => _up -= d.primaryDelta ?? 0,
      onVerticalDragEnd: (d) {
        if (_up > _distance || (d.primaryVelocity ?? 0) < -_velocity) {
          widget.onSwipe();
        }
      },
      child: widget.child,
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.path, required this.colors});

  final String? path;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    const size = 40.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: path != null
          ? Image.file(
              File(path!),
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: 120,
              gaplessPlayback: true,
            )
          : Container(
              width: size,
              height: size,
              color: colors.textSecondary.withValues(alpha: 0.1),
              child: Icon(
                LucideIcons.eighthNotes,
                size: AppIconSize.artBar,
                color: colors.textSecondary,
              ),
            ),
    );
  }
}

class _Titles extends StatelessWidget {
  const _Titles({required this.player});

  final PlayerStateModel player;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MarqueeText(
          player.title ?? '',
          style: const TextStyle(
            fontSize: AppTextSize.body,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        // Controlling another device: where it plays, instead.
        if (context.select<RemoteControl?, bool>(
          (r) => r?.isControlling ?? false,
        ))
          const PlayingOnLabel(
            short: true,
            fontSize: AppTextSize.meta,
            color: playerAccent,
          )
        else
          MarqueeText(
            player.author ?? '',
            style: TextStyle(
              fontSize: AppTextSize.meta,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
      ],
    );
  }
}

class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.player});

  final PlayerStateModel player;

  @override
  Widget build(BuildContext context) {
    final total = player.duration.inMilliseconds;
    final done = total <= 0
        ? 0.0
        : (player.position.inMilliseconds / total).clamp(0.0, 1.0);
    return SizedBox(
      height: 2,
      child: LinearProgressIndicator(
        value: done,
        minHeight: 2,
        backgroundColor: Colors.white.withValues(alpha: 0.18),
        valueColor: const AlwaysStoppedAnimation(Colors.white),
      ),
    );
  }
}

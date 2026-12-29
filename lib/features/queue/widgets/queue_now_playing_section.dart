// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/queue/widgets/queue_fly_orchestrator.dart';
import 'package:burbeat/features/queue/widgets/queue_now_playing_tile.dart';
import 'package:burbeat/features/queue/widgets/queue_section_header.dart';

import '../../../core/l10n/language.dart';

/// The "Now playing" sliver group: section header + the current-song tile with
/// the fly cross-fade.
///
/// Two stacked [NowPlayingTile] layers (OLD + NEW) let the current song
/// cross-fade during a fly without remounting the tile (so its artwork bitmap
/// never re-resolves → no flicker). The cross-fade math is driven by the
/// [QueueFlyOrchestrator] state.
class QueueNowPlayingSection extends StatelessWidget {
  const QueueNowPlayingSection({
    super.key,
    required this.npKey,
    required this.current,
  });

  /// Applied to the RepaintBoundary around the tile so the view can capture
  /// the Now Playing rect (fly source for forward, source/dest for back).
  final GlobalKey npKey;
  final Song current;

  @override
  Widget build(BuildContext context) {
    final fly = context.watch<QueueFlyOrchestrator>();
    final queue = context.read<QueueStateModel>();

    return SliverMainAxisGroup(
      slivers: [
        QueueSectionHeader(title: tr.nowPlaying),
        SliverToBoxAdapter(
          child: RepaintBoundary(
            key: npKey,
            child: AnimatedBuilder(
              animation:
                  fly.flyProgress ?? const AlwaysStoppedAnimation<double>(0),
              builder: (_, _) => _buildChild(fly, queue),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChild(QueueFlyOrchestrator fly, QueueStateModel queue) {
    // Regimes (mirror of the old _buildNowPlayingChild):
    //   - Not fading: OLD opacity 0 (ignored), NEW opacity 1.
    //   - Back pre-launch: OLD opacity 1 to cover NP before the overlay paints.
    //   - Back launched: OLD opacity 0 (overlay carries the OLD song away).
    //   - Forward: OLD 1→0 and NEW 0→1 cross-fade over the last 30%.
    final fading = fly.isFlying && fly.oldCurrentBeforeFly != null;
    // Same song flying in/out (a duplicate): OLD and NEW are visually
    // identical, so a cross-fade would just dim the tile mid-way (two 0.5
    // layers). Skip it — show NEW at full opacity and let the overlay copy
    // fade out cleanly on top.
    final sameSong =
        fading && fly.oldCurrentBeforeFly!.youtubeId == current.youtubeId;
    final t = fly.flyProgress?.value ?? 0.0;
    final fadeT = ((t - 0.70) / 0.30).clamp(0.0, 1.0);

    final double oldOpacity;
    final double newOpacity;
    if (!fading || sameSong) {
      oldOpacity = 0.0;
      newOpacity = 1.0;
    } else if (fly.preLaunch) {
      oldOpacity = 1.0;
      newOpacity = 0.0;
    } else if (fly.isBackFly) {
      oldOpacity = 0.0;
      newOpacity = 1.0;
    } else {
      oldOpacity = (1.0 - fadeT).clamp(0.0, 1.0);
      newOpacity = fadeT;
    }

    final oldSong = fly.oldCurrentBeforeFly ?? current;

    return Stack(
      children: [
        IgnorePointer(
          ignoring: oldOpacity == 0.0,
          child: Opacity(
            opacity: oldOpacity,
            child: NowPlayingTile(song: oldSong),
          ),
        ),
        Opacity(
          opacity: newOpacity,
          child: NowPlayingTile(
            song: current,
            onPlayNext: () => queue.enqueueUpNext(current),
          ),
        ),
      ],
    );
  }
}

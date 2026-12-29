// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:burbeat/features/player/state/immersive.model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/core/theme/custom_colors.dart';
import '../controls/player_controls.widget.dart';
import 'immersive_scope.widget.dart';

/// High-level shell for the player UI.
///
/// Responsibilities:
/// - Renders the screen content passed via [child].
/// - Adds bottom padding when a track is active to reserve space for the
///   fixed controls bar.
/// - Shows a full-bleed artwork overlay when the player is expanded
///   (`!state.isMinimized`), leaving room at the bottom for the controls bar.
/// - On the whole screen (see [ImmersiveModel]) the player reaches the
///   bottom, under the bar, so nothing moves when the bar hides.
/// - Anchors a single, fixed instance of [PlayerControls] at the bottom.
///
/// Notes:
/// - The minimized/expanded state lives in [PlayerStateModel].
/// - This widget does not own playback state; it only reads and renders it.
class PlayerView extends StatelessWidget {
  const PlayerView({super.key, required this.child});

  /// Main page content (e.g., search, downloads list, etc.).
  final Widget child;

  /// The controls bar's height.
  static double barHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 900 ? 88.0 : 80.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final state = context.watch<PlayerStateModel>();
    final immersive = context.watch<ImmersiveModel?>();

    final hasTrack = state.currentFile != null;
    final height = barHeight(context);

    // Reserve exactly the bar's height when a track exists. Breathing room
    // above the bar belongs to each scrollable list (bottom padding), so
    // there is no fixed empty strip.
    final body = Padding(
      padding: EdgeInsets.only(
        bottom: hasTrack && !(immersive?.isOn ?? false) ? height : 0,
      ),
      child: child,
    );

    return Stack(
      children: [
        body,

        // Fixed controls bar: single instance that remains mounted.
        if (hasTrack)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: height,
            child: AnimatedSlide(
              offset: Offset(0, immersive?.isHidden ?? false ? 1 : 0),
              duration: ImmersiveFade.duration,
              curve: Curves.easeInOut,
              child: Material(
                color: colors.background,
                child: Center(
                  child: PlayerControls(
                    key: const ValueKey('controls'),
                    showSlider: true,
                    showViewToggle: true,
                    isExpanded: !state.isMinimized,
                    onToggleView: state.toggleMinimized,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

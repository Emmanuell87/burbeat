// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

library;

/// Player Controls library
///
/// This library assembles the player’s control surface from modular parts:
/// - Behaviors: keyboard scope, slider keyboard wrapper, global key binder
/// - Blocks: now playing, transport (play/pause, prev/next, optional progress),
///   and right-side utilities (volume, expand/collapse)
///
/// It exposes a single public widget: [PlayerControls]. All other pieces are
/// kept private via `part` files to keep the external API compact.

import 'dart:io';
import 'dart:math' as math;

import 'package:burbeat/features/player/widgets/behaviors/keyboard_nudge_scope.dart';
import 'package:burbeat/features/player/widgets/behaviors/keyboard_slider_wrapper.dart';
import 'package:burbeat/features/player/widgets/behaviors/keyboard_global_binder.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:provider/provider.dart';

import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/player/models/sleep_timer_options.dart';
import 'package:burbeat/core/ui/marquee_text.dart';
import 'package:burbeat/core/ui/volume_icon.dart';
import 'package:burbeat/core/utils/time_format.dart';
import 'package:burbeat/features/player/widgets/controls/player_bar_layout.dart';
import 'package:burbeat/core/platform/app_window.dart';
import 'package:burbeat/features/remote/state/remote_control.dart';
import 'package:burbeat/features/remote/widgets/devices_button.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:burbeat/core/ui/buttons/circular_control_button.dart';
import 'package:burbeat/features/player/state/artwork_panel.model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/player/widgets/loading_ring.dart';
import 'package:burbeat/features/queue/state/queue_panel.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/core/theme/custom_colors.dart';
import 'package:burbeat/core/ui/menu_tile.dart';
import 'package:burbeat/core/theme/text_styles.dart';
import 'package:burbeat/core/theme/icon_sizes.dart';
import '../../../../core/l10n/language.dart';

// Parts (kept private to this library)
part 'parts/disappearing_thumb_shape.dart';

part 'parts/hover_time_label.dart';

part 'parts/progress_slider.dart';

part 'parts/styled_slider_theme.dart';

part 'parts/player_track_shape.dart';

part 'parts/volume_control.dart';

// Private blocks that compose the surface
part 'parts/blocks/now_playing.dart';

part 'parts/blocks/playback_controls.dart';

part 'parts/blocks/utilities.dart';

/// High-level player control surface.
///
/// Layout:
/// - Left: now-playing metadata (title/artist/art)
/// - Center: transport (prev / play-pause / next) + optional progress slider
/// - Right: utilities (volume and optional expand/collapse toggle; some
///   under a "more" button in a narrow window)
///
/// Keyboard:
/// - Wrapped in [KeyboardNudgeScope] so arrow keys can “nudge” sliders
///   (and Shift+Arrows can perform fast nudges) via the internal behaviors.
///
/// State:
/// - This widget reads playback/UI state from [PlayerStateModel] via Provider
///   and forwards the relevant bits into its private blocks.
///
/// Parameters:
/// - [showSlider] toggles the progress slider under the transport controls.
/// - [showViewToggle] shows the expand/collapse icon on the right block.
/// - [isExpanded] indicates the current expanded state (drives the toggle icon).
/// - [onToggleView] is invoked when the expand/collapse button is pressed.
class PlayerControls extends StatelessWidget {
  /// Whether to show the center block’s progress slider.
  final bool showSlider;

  /// Whether to show the right-side expand/collapse toggle.
  final bool showViewToggle;

  /// Current expanded state (drives toggle icon only).
  final bool isExpanded;

  /// Callback for expand/collapse requests.
  final VoidCallback? onToggleView;

  const PlayerControls({
    super.key,
    this.showSlider = true,
    this.showViewToggle = false,
    this.isExpanded = false,
    this.onToggleView,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final state = context.watch<PlayerStateModel>();

    // Scope enables arrow-key nudges and shift-fast behavior for nested sliders.
    return KeyboardNudgeScope(
      // Side blocks are measured first; the controls are centered in the
      // room left between them (see PlayerBarLayoutDelegate).
      child: LayoutBuilder(
        builder: (context, bar) => CustomMultiChildLayout(
          delegate: PlayerBarLayoutDelegate(),
          children: [
            LayoutId(id: PlayerBarSlot.left, child: const _NowPlayingBlock()),
            LayoutId(
              id: PlayerBarSlot.center,
              child: _PlaybackControlsBlock(
                state: state,
                colors: colors,
                showSlider: showSlider,
              ),
            ),
            LayoutId(
              id: PlayerBarSlot.right,
              child: _UtilitiesBlock(
                colors: colors,
                folded:
                    AppWindow.isSupported &&
                    bar.maxWidth < PlayerBarLayoutDelegate.allUtilitiesFrom,
                showViewToggle: showViewToggle,
                isExpanded: isExpanded,
                onToggleView: onToggleView,
                state: state,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

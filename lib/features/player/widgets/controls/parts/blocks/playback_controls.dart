// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of '../../player_controls.widget.dart';

/// Center block: previous / play-pause / next + time slider.
class _PlaybackControlsBlock extends StatelessWidget {
  const _PlaybackControlsBlock({
    required this.state,
    required this.colors,
    this.showSlider = true,
  });

  final PlayerStateModel state;
  final CustomColors colors;
  final bool showSlider;

  @override
  Widget build(BuildContext context) {
    const sideDim = 28.0;
    const sideIcon = AppIconSize.action; // shuffle, previous, next, repeat
    const centerDim = 34.0;
    const centerIcon = AppIconSize.action; // play / pause

    final queue = context.watch<QueueStateModel>();
    final shuffleOn = queue.shuffleEnabled;
    final repeat = queue.repeatMode;
    final inactiveColor = colors.textPrimary;

    return KeyboardGlobalBinder(
      bindings: {
        LogicalKeyboardKey.space: () {
          state.playOrPause();
        },
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            // Always one row: smaller if it ever had no room.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  // Shuffle
                  IconButton(
                    tooltip: shuffleOn ? tr.shuffleOn : tr.shuffleOff,
                    onPressed: () => queue.setShuffle(!shuffleOn),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      LucideIcons.shuffle,
                      size: sideIcon,
                      color: shuffleOn ? colors.brand : inactiveColor,
                    ),
                  ),
                  // Transport glyphs stay Material (filled): Lucide is
                  // outline-only and the user prefers solid transport icons.
                  CircularControlButton(
                    icon: Icons.skip_previous,
                    tooltip: tr.previous,
                    onPressed: queue.previous,
                    dimension: sideDim,
                    iconSize: sideIcon,
                  ),
                  LoadingRing(
                    size: centerDim + 6,
                    color: colors.brand,
                    child: CircularControlButton(
                      icon: state.isPlaying ? Icons.pause : Icons.play_arrow,
                      tooltip: state.isPlaying ? tr.pause : tr.play,
                      onPressed: () {
                        state.playOrPause();
                      },
                      dimension: centerDim,
                      iconSize: centerIcon,
                      filled: true,
                    ),
                  ),
                  CircularControlButton(
                    icon: Icons.skip_next,
                    tooltip: tr.next,
                    onPressed: queue.next,
                    dimension: sideDim,
                    iconSize: sideIcon,
                  ),
                  // Repeat
                  IconButton(
                    tooltip: tr.repeatIs(repeat.label),
                    onPressed: () => queue.setRepeat(repeat.next()),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      _repeatIcon(repeat),
                      size: sideIcon,
                      color: repeat.isOff ? inactiveColor : colors.brand,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Fills the center slot, which the bar layout sizes to the room
          // between the side blocks (capped 55% → 40% of the bar).
          if (showSlider) _ProgressSlider(state: state, colors: colors),
        ],
      ),
    );
  }

  static IconData _repeatIcon(RepeatMode m) => switch (m) {
    RepeatMode.off => LucideIcons.repeat,
    RepeatMode.all => LucideIcons.repeat,
    RepeatMode.one => LucideIcons.repeat1,
  };
}

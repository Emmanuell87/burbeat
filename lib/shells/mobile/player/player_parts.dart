// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../features/player/models/repeat_mode.dart';
import '../../../features/player/state/player_state.model.dart';
import '../../../features/player/widgets/loading_ring.dart';
import '../../../features/queue/state/queue_state.model.dart';

/// Light text on the player's artwork-colored background.
const playerTextDim = Color(0xCCFFFFFF);

/// Accent for things that are on (shuffle, repeat, timer).
const playerAccent = Color(0xFFCE93D8);

/// `m:ss`, or `h:mm:ss` from an hour on.
String formatTime(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

/// The song's progress: a draggable bar (seeks when let go) with the time
/// played and the length under it.
class PlayerProgress extends StatefulWidget {
  const PlayerProgress({super.key});

  @override
  State<PlayerProgress> createState() => _PlayerProgressState();
}

class _PlayerProgressState extends State<PlayerProgress> {
  /// While dragging: where the thumb is (ms); the player keeps playing.
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerStateModel>();
    final total = player.duration.inMilliseconds.toDouble();
    final pos = (_drag ?? player.position.inMilliseconds.toDouble()).clamp(
      0.0,
      total > 0 ? total : 0.0,
    );
    const times = TextStyle(
      color: playerTextDim,
      fontSize: AppTextSize.tiny,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: Colors.white,
            inactiveTrackColor: Colors.white.withValues(alpha: 0.25),
            thumbColor: Colors.white,
            overlayColor: Colors.white.withValues(alpha: 0.12),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            trackShape: const RoundedRectSliderTrackShape(),
          ),
          child: SizedBox(
            height: 24,
            child: Slider(
              value: pos,
              max: total > 0 ? total : 1,
              onChanged: total > 0 ? (v) => setState(() => _drag = v) : null,
              onChangeEnd: total > 0
                  ? (v) {
                      player.seek(Duration(milliseconds: v.round()));
                      setState(() => _drag = null);
                    }
                  : null,
              padding: EdgeInsets.zero,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(formatTime(Duration(milliseconds: pos.round())), style: times),
            Text(formatTime(player.duration), style: times),
          ],
        ),
      ],
    );
  }
}

/// Previous, play / pause (a white round button) and next; with
/// [withModes], shuffle and repeat at the ends.
class PlayerTransport extends StatelessWidget {
  const PlayerTransport({super.key, this.withModes = true, this.playSize = 72});

  final bool withModes;

  /// Side of the round play / pause button.
  final double playSize;

  @override
  Widget build(BuildContext context) {
    // Only what these buttons show: not every position change.
    final player = context.read<PlayerStateModel>();
    final playing = context.select<PlayerStateModel, bool>((p) => p.isPlaying);
    final queue = context.watch<QueueStateModel>();
    final shuffle = queue.shuffleEnabled;
    final repeat = queue.repeatMode;

    final skipSize = AppIconSize.playerSkip * (playSize / 72);
    final play = Material(
      color: Colors.white,
      shape: const CircleBorder(),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        customBorder: const CircleBorder(),
        onTap: () => playing ? player.pause() : player.play(),
        child: SizedBox.square(
          dimension: playSize,
          child: LoadingRing(
            size: playSize - 8,
            color: Colors.black54,
            child: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: AppIconSize.playerPlay * (playSize / 72),
              color: Colors.black,
              semanticLabel: playing ? tr.pause : tr.play,
            ),
          ),
        ),
      ),
    );
    final previous = IconButton(
      tooltip: tr.previous,
      onPressed: queue.previous,
      icon: Icon(Icons.skip_previous_rounded, size: skipSize),
      color: Colors.white,
    );
    final next = IconButton(
      tooltip: tr.next,
      onPressed: queue.next,
      icon: Icon(Icons.skip_next_rounded, size: skipSize),
      color: Colors.white,
    );

    if (!withModes) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          previous,
          const SizedBox(width: 28),
          play,
          const SizedBox(width: 28),
          next,
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _ModeButton(
          tooltip: shuffle ? tr.shuffleOn : tr.shuffleOff,
          icon: LucideIcons.shuffle,
          on: shuffle,
          onPressed: () => queue.setShuffle(!shuffle),
        ),
        previous,
        play,
        next,
        _ModeButton(
          tooltip: tr.repeatIs(repeat.label),
          icon: repeat == RepeatMode.one
              ? LucideIcons.repeat1
              : LucideIcons.repeat,
          on: !repeat.isOff,
          onPressed: () => queue.setRepeat(repeat.next()),
        ),
      ],
    );
  }
}

/// Shuffle / repeat: purple with a dot under it while on. The dot hangs
/// below the icon without taking room, so the icon stays centered on the
/// row like the other buttons.
class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.tooltip,
    required this.icon,
    required this.on,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final bool on;
  final VoidCallback onPressed;

  /// The "on" dot's size and its gap under the icon.
  static const double _dot = 4, _dotGap = 3;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Icon(
            icon,
            size: AppIconSize.large,
            color: on ? playerAccent : Colors.white,
          ),
          if (on)
            const Positioned(
              bottom: -(_dotGap + _dot),
              child: SizedBox.square(
                dimension: _dot,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: playerAccent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

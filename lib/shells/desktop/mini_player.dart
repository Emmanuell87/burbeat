// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/l10n/language.dart';
import '../../core/models/song.dart';
import '../../core/platform/app_window.dart';
import '../../core/theme/icon_sizes.dart';
import '../../core/theme/text_styles.dart';
import '../../core/ui/buttons/circular_control_button.dart';
import '../../core/ui/volume_icon.dart';
import '../../core/utils/time_format.dart';
import '../../features/downloads/widgets/keep_button.dart';
import '../../features/library/state/library_model.dart';
import '../../features/player/models/repeat_mode.dart';
import '../../features/player/state/player_state.model.dart';
import '../../features/queue/state/queue_state.model.dart';
import '../../features/remote/state/remote_control.dart';
import '../../features/streaming/stream_actions.dart';
import 'bubble.dart';

/// The miniplayer (desktop): the window shrunk to the song's cover, on top
/// of the other windows. Its title and artist over the bottom, and a thin
/// line for how far it went. The mouse over it shows the controls (shuffle,
/// previous, play/pause, next, repeat), the volume (its icon; over it, the bar), where the song goes to
/// jump in it, a heart to keep it in the library (then, the button to
/// download it), the button back to the
/// full window and the one down to the bubble;
/// dragging anywhere else moves the window. Space plays or pauses, Esc goes
/// back.
/// Beside the bubble ([peek]) it goes when the mouse leaves, unless pinned:
/// a button, in the place of the bubble's, leaves it there on its own. Until
/// then it isn't dragged, the bubble is.
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, this.peek = false, this.hovered = false});

  final bool peek;

  /// What's on (shuffle, repeat, a kept song). Over a cover the brand's color
  /// gets lost, and the theme's light one is almost the white of what's off.
  static const Color lit = Color(0xFFD863F0);

  /// Starts with the controls showing (screenshots).
  final bool hovered;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  late bool _hover = widget.hovered;

  /// A slider is held: the controls stay, wherever the mouse goes.
  bool _held = false;

  void _hold() {
    setState(() => _held = true);
    if (widget.peek) AppWindow.instance.holdPeek();
  }

  void _letGo() {
    setState(() => _held = false);
    if (widget.peek) AppWindow.instance.letPeekGo();
  }

  static const _dim = Color(0xB3FFFFFF);

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerStateModel>();
    final queue = context.watch<QueueStateModel>();
    final over = _hover || _held;
    // Controlling a phone: it has no volume in the app.
    final hasVolume =
        PlayerStateModel.hasVolumeControl &&
        context.select<RemoteControl?, bool>(
          (r) => !(r?.isControlling ?? false) || r!.hasVolume,
        );
    final art = player.backgroundUrl;
    final total = player.duration.inMilliseconds;
    final done = total <= 0
        ? 0.0
        : (player.position.inMilliseconds / total).clamp(0.0, 1.0);
    final window = AppWindow.instance;
    // Beside the bubble, a click doesn't keep the keyboard.
    VoidCallback control(VoidCallback action) => widget.peek
        ? () {
            action();
            window.peekUsed();
          }
        : action;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): player.playOrPause,
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            widget.peek ? window.hidePeek() : window.setMini(false),
      },
      child: Focus(
        autofocus: true,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = widget.hovered),
          // Not at once: going over the buttons to reach one, each would
          // show its name over the others.
          child: TooltipTheme(
            data: const TooltipThemeData(
              waitDuration: Duration(milliseconds: 300),
            ),
            child: Material(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (art != null)
                    Image.file(
                      File(art),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const _NoArt(),
                    )
                  else
                    const _NoArt(),
                  // Dragging the window: everywhere the buttons aren't.
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: widget.peek
                        ? null
                        : (_) => windowManager.startDragging(),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: over
                              ? const [Color(0x8C000000), Color(0xD9000000)]
                              : const [Color(0x00000000), Color(0xCC000000)],
                          stops: over ? const [0, 1] : const [0.45, 1],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    right: over ? 14 + _Keep.size : 14,
                    bottom: 14,
                    child: IgnorePointer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            player.title ?? tr.nothingPlaying,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: AppTextSize.body,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if ((player.author ?? '').isNotEmpty)
                            Text(
                              player.author!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _dim,
                                fontSize: AppTextSize.meta,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (!over)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 3,
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: done,
                        child: ColoredBox(color: MiniPlayer.lit),
                      ),
                    ),
                  if (over)
                    Positioned.fill(
                      // The keyboard stays with the miniplayer (Space, Esc):
                      // these go when the mouse leaves.
                      child: ExcludeFocus(
                        child: Stack(
                          children: [
                            Positioned(
                              left: 14,
                              right: 14,
                              bottom: 52,
                              child: _Progress(
                                player: player,
                                onHold: _hold,
                                onLetGo: _letGo,
                              ),
                            ),
                            Positioned(
                              right: 8,
                              bottom: 14,
                              child: _Keep(
                                song: queue.current,
                                control: control,
                              ),
                            ),
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                // Smaller in the smallest miniplayer.
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CircularControlButton(
                                        icon: LucideIcons.shuffle,
                                        tooltip: queue.shuffleEnabled
                                            ? tr.shuffleOn
                                            : tr.shuffleOff,
                                        onPressed: control(
                                          () => queue.setShuffle(
                                            !queue.shuffleEnabled,
                                          ),
                                        ),
                                        dimension: 36,
                                        iconSize: AppIconSize.action,
                                        foregroundColor: queue.shuffleEnabled
                                            ? MiniPlayer.lit
                                            : Colors.white,
                                      ),
                                      const SizedBox(width: 8),
                                      CircularControlButton(
                                        icon: Icons.skip_previous,
                                        tooltip: tr.previous,
                                        onPressed: control(queue.previous),
                                        dimension: 40,
                                        iconSize: AppIconSize.large,
                                        foregroundColor: Colors.white,
                                      ),
                                      const SizedBox(width: 14),
                                      CircularControlButton(
                                        icon: player.isPlaying
                                            ? Icons.pause
                                            : Icons.play_arrow,
                                        tooltip: player.isPlaying
                                            ? tr.pause
                                            : tr.play,
                                        onPressed: control(player.playOrPause),
                                        dimension: 52,
                                        iconSize: AppIconSize.large,
                                        filled: true,
                                      ),
                                      const SizedBox(width: 14),
                                      CircularControlButton(
                                        icon: Icons.skip_next,
                                        tooltip: tr.next,
                                        onPressed: control(queue.next),
                                        dimension: 40,
                                        iconSize: AppIconSize.large,
                                        foregroundColor: Colors.white,
                                      ),
                                      const SizedBox(width: 8),
                                      CircularControlButton(
                                        icon: queue.repeatMode == RepeatMode.one
                                            ? LucideIcons.repeat1
                                            : LucideIcons.repeat,
                                        tooltip: tr.repeatIs(
                                          queue.repeatMode.label,
                                        ),
                                        onPressed: control(
                                          () => queue.setRepeat(
                                            queue.repeatMode.next(),
                                          ),
                                        ),
                                        dimension: 36,
                                        iconSize: AppIconSize.action,
                                        foregroundColor: queue.repeatMode.isOff
                                            ? Colors.white
                                            : MiniPlayer.lit,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (hasVolume)
                              Positioned(
                                top: 6,
                                left: 46,
                                right: 50,
                                height: 40,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: _Volume(
                                    player: player,
                                    control: control,
                                    onHold: _hold,
                                    onLetGo: _letGo,
                                  ),
                                ),
                              ),
                            Positioned(
                              top: 6,
                              left: 6,
                              child: IconButton(
                                tooltip: widget.peek
                                    ? tr.keepItOpen
                                    : tr.bubble,
                                onPressed: () => window.setBubble(!widget.peek),
                                icon: Icon(
                                  widget.peek
                                      ? LucideIcons.pin
                                      : LucideIcons.circleDot,
                                  size: AppIconSize.small,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            Positioned(
                              top: 6,
                              right: 6,
                              child: IconButton(
                                tooltip: tr.backToFullWindow,
                                onPressed: window.openFull,
                                icon: const Icon(
                                  LucideIcons.maximize2,
                                  size: AppIconSize.small,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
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

/// The look of the miniplayer's sliders: thin and white, over the cover.
class _SliderLook extends StatelessWidget {
  const _SliderLook({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SliderTheme(
    data: const SliderThemeData(
      trackHeight: 4,
      activeTrackColor: Colors.white,
      inactiveTrackColor: Colors.white30,
      thumbColor: Colors.white,
      thumbShape: RoundSliderThumbShape(
        enabledThumbRadius: 5,
        elevation: 0,
        pressedElevation: 0,
      ),
      overlayShape: RoundSliderOverlayShape(overlayRadius: 0),
      padding: EdgeInsets.zero,
    ),
    child: SizedBox(height: 20, child: child),
  );
}

/// How far the song went, with its times. It jumps when let go.
class _Progress extends StatefulWidget {
  const _Progress({
    required this.player,
    required this.onHold,
    required this.onLetGo,
  });

  final PlayerStateModel player;
  final VoidCallback onHold;
  final VoidCallback onLetGo;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> {
  /// Where it's being dragged to (ms).
  double? _to;

  @override
  Widget build(BuildContext context) {
    final total = widget.player.duration;
    final max = total.inMilliseconds.clamp(1, 1 << 31).toDouble();
    final at = (_to ?? widget.player.position.inMilliseconds.toDouble()).clamp(
      0.0,
      max,
    );
    const style = TextStyle(
      color: Colors.white,
      fontSize: AppTextSize.tiny,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Row(
      children: [
        Text(formatTimestamp(Duration(milliseconds: at.round())), style: style),
        const SizedBox(width: 8),
        Expanded(
          child: _SliderLook(
            child: Slider(
              max: max,
              value: at,
              onChangeStart: (_) => widget.onHold(),
              onChanged: (v) => setState(() => _to = v),
              onChangeEnd: (v) async {
                widget.onLetGo();
                await widget.player.seek(Duration(milliseconds: v.round()));
                if (mounted) setState(() => _to = null);
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(formatTimestamp(total), style: style),
      ],
    );
  }
}

/// The volume: its icon (a click mutes) and, with the mouse over it, its bar.
class _Volume extends StatefulWidget {
  const _Volume({
    required this.player,
    required this.control,
    required this.onHold,
    required this.onLetGo,
  });

  final PlayerStateModel player;
  final VoidCallback Function(VoidCallback action) control;
  final VoidCallback onHold;
  final VoidCallback onLetGo;

  @override
  State<_Volume> createState() => _VolumeState();
}

class _VolumeState extends State<_Volume> {
  bool _over = false;
  bool _held = false;

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final volume = player.volume.clamp(0.0, 1.0);
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularControlButton(
            icon: volumeIcon(volume),
            tooltip: player.isMuted ? tr.unmute : tr.mute,
            onPressed: widget.control(player.toggleMute),
            dimension: 28,
            iconSize: AppIconSize.small,
            foregroundColor: Colors.white,
          ),
          if (_over || _held)
            Flexible(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 120),
                builder: (_, shown, child) =>
                    Opacity(opacity: shown, child: child),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 110),
                  // So the thumb, at its end, is still over it.
                  padding: const EdgeInsets.only(right: 6),
                  child: _SliderLook(
                    child: Slider(
                      value: volume,
                      onChangeStart: (_) {
                        _held = true;
                        widget.onHold();
                        player.beginVolumeGesture(player.volume);
                      },
                      onChanged: player.setVolume,
                      onChangeEnd: (v) {
                        setState(() => _held = false);
                        player.endVolumeGesture(v);
                        widget.onLetGo();
                      },
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Keeps the song in the library; once there, gets its file. Lit from then on.
class _Keep extends StatelessWidget {
  const _Keep({required this.song, required this.control});

  static const double size = 32;

  final Song? song;
  final VoidCallback Function(VoidCallback action) control;

  @override
  Widget build(BuildContext context) {
    final song = this.song;
    if (song == null) return const SizedBox.shrink();
    // Taken out of the library while it plays from its file.
    if (!song.isStream &&
        !context.select<LibraryModel, bool>((l) => l.has(song.youtubeId))) {
      return const SizedBox.shrink();
    }
    return IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          fixedSize: const Size.square(size),
          minimumSize: const Size.square(size),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          enabledMouseCursor: SystemMouseCursors.click,
        ),
      ),
      child: KeepButton(
        videoId: song.youtubeId,
        color: Colors.white,
        lit: MiniPlayer.lit,
        onKeep: control(() => addToLibrary(context, song, quietly: true)),
        onDownload: control(() => downloadStreamedSong(context, song)),
      ),
    );
  }
}

class _NoArt extends StatelessWidget {
  const _NoArt();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF1C1C1F),
    child: Center(
      child: FractionallySizedBox(
        widthFactor: 0.3,
        child: FittedBox(
          child: Icon(
            LucideIcons.eighthNotes,
            color: Colors.white.withValues(alpha: 0.3),
          ),
        ),
      ),
    ),
  );
}

/// The desktop app: [shell], or the miniplayer (or the bubble) over it
/// while the window is one. The shell stays (hidden, at its last size, its animations stopped)
/// so going back finds it as it was.
class DesktopRoot extends StatefulWidget {
  const DesktopRoot({super.key, required this.shell});

  final Widget shell;

  @override
  State<DesktopRoot> createState() => _DesktopRootState();
}

class _DesktopRootState extends State<DesktopRoot> {
  Size _full = Size.zero;

  @override
  Widget build(BuildContext context) {
    final window = AppWindow.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([window.isMini, window.isBubble]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final bubble = window.isBubble.value;
          final mini = window.isMini.value || bubble;
          if (!mini) _full = box.biggest;
          return Stack(
            children: [
              TickerMode(
                enabled: !mini,
                child: Offstage(
                  offstage: mini,
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: _full.width,
                    maxWidth: _full.width,
                    minHeight: _full.height,
                    maxHeight: _full.height,
                    child: widget.shell,
                  ),
                ),
              ),
              if (bubble)
                const Positioned.fill(child: Bubble())
              else if (mini)
                const Positioned.fill(child: MiniPlayer()),
            ],
          );
        },
      ),
    );
  }
}

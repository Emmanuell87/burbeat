// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../features/player/models/repeat_mode.dart';
import '../../../features/player/models/sleep_timer_options.dart';
import '../../../features/player/state/player_state.model.dart';
import '../../../features/queue/state/queue_state.model.dart';
import '../../../features/queue/widgets/queue_header_bar.dart';
import '../../../features/queue/widgets/queue_view.widget.dart';
import 'player_parts.dart';

/// Sheets that slide up over the player. They close by dragging their
/// handle down, tapping above them, or the back button.

/// Pause after a time, or when the song ends; with "Turn off timer" while
/// one is set.
Future<void> showSleepTimerSheet(BuildContext context) {
  final colors = Theme.of(context).extension<CustomColors>()!;
  return showModalBottomSheet<void>(
    context: context,
    // As tall as its options (by default a sheet stops at about half the
    // screen and these would scroll).
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: colors.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => const _SleepTimerSheet(),
  );
}

/// The queue, with Shuffle, Repeat and Timer at the bottom. It opens a bit
/// over half the screen and grows to all of it (see [_QueueSheet]).
Future<void> showQueueSheet(BuildContext context) =>
    Navigator.of(context).push(queueSheetRoute(context));

/// The route [showQueueSheet] pushes: the player keeps it, to close it when
/// the phone turns to landscape (where the queue goes beside the controls).
/// Without [animate] it's there at once; closing it still animates.
Route<void> queueSheetRoute(BuildContext context, {bool animate = true}) {
  final colors = Theme.of(context).extension<CustomColors>()!;
  final strings = MaterialLocalizations.of(context);
  return ModalBottomSheetRoute<void>(
    capturedThemes: InheritedTheme.capture(
      from: context,
      to: Navigator.of(context).context,
    ),
    barrierLabel: strings.scrimOnTapHint(strings.bottomSheetLabel),
    barrierOnTapHint: strings.scrimOnTapHint(strings.bottomSheetLabel),
    isScrollControlled: true,
    useSafeArea: true,
    // The sheet resizes itself (its own handle), instead of only closing.
    showDragHandle: false,
    enableDrag: false,
    sheetAnimationStyle: animate
        ? null
        : const AnimationStyle(duration: Duration.zero),
    backgroundColor: colors.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => const _QueueSheet(),
  );
}

/// The queue sheet's sizes: it opens at [_open] of the screen and grows to
/// all of it, by dragging its top (handle and title) or scrolling the list
/// up; it settles at either. Down to [_closed], it closes.
class _QueueSheet extends StatefulWidget {
  const _QueueSheet();

  @override
  State<_QueueSheet> createState() => _QueueSheetState();
}

class _QueueSheetState extends State<_QueueSheet> {
  static const double _open = 0.6;
  static const double _full = 1;
  static const double _closed = 0.25;

  /// Faster than this (px/s), a release goes on to the next size.
  static const double _fling = 700;

  final _sheet = DraggableScrollableController();

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails d) {
    final size = _sheet.size - _sheet.pixelsToSize(d.delta.dy);
    _sheet.jumpTo(size.clamp(_closed, _full));
  }

  /// Let go of the top: on to the next size if flung, else the nearest one;
  /// the smallest closes it.
  void _release(DragEndDetails d) {
    const stops = [_closed, _open, _full];
    final size = _sheet.size;
    final velocity = d.primaryVelocity ?? 0; // down is positive
    final double target;
    if (velocity > _fling) {
      target = stops.lastWhere((s) => s < size - 0.01, orElse: () => _closed);
    } else if (velocity < -_fling) {
      target = stops.firstWhere((s) => s > size + 0.01, orElse: () => _full);
    } else {
      target = stops.reduce(
        (a, b) => (a - size).abs() <= (b - size).abs() ? a : b,
      );
    }
    if (target == _closed) {
      Navigator.of(context).pop();
      return;
    }
    _sheet.animateTo(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return DraggableScrollableSheet(
      controller: _sheet,
      expand: false,
      initialChildSize: _open,
      minChildSize: _closed,
      maxChildSize: _full,
      // Scrolling the list also resizes it; it settles at these.
      snap: true,
      snapSizes: const [_open],
      builder: (context, scroll) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: _drag,
            onVerticalDragEnd: _release,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.textSecondary.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Its ✕ closes the desktop's side panel; not needed here.
                const QueueHeaderBar(showClose: false),
              ],
            ),
          ),
          Expanded(
            child: QueueView(showHeader: false, scrollController: scroll),
          ),
          const _QueueActions(),
        ],
      ),
    );
  }
}

class _SleepTimerSheet extends StatefulWidget {
  const _SleepTimerSheet();

  @override
  State<_SleepTimerSheet> createState() => _SleepTimerSheetState();
}

class _SleepTimerSheetState extends State<_SleepTimerSheet> {
  double? _dragVolume;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final player = context.read<PlayerStateModel>();
    final volume = context.select<PlayerStateModel, double>((p) => p.volume);
    final remaining = context.select<PlayerStateModel, Duration?>(
      (p) => p.sleepRemaining,
    );
    final atEnd = context.select<PlayerStateModel, bool>(
      (p) => p.sleepAtTrackEnd,
    );
    final active = remaining != null || atEnd;

    // Shorter than a default row (56): eight of them add up.
    Widget option(String label, VoidCallback onTap, {Color? color}) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      minTileHeight: 46,
      shape: const RoundedRectangleBorder(),
      title: Text(label, style: TextStyle(color: color)),
      onTap: () {
        onTap();
        Navigator.of(context).pop();
      },
    );

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr.sleepTimer,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: AppTextSize.subtitle,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (active)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                SleepTimerOptions.status(remaining: remaining, atEnd: atEnd),
                textAlign: TextAlign.center,
                style: const TextStyle(color: playerAccent),
              ),
            ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              tr.volume,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: AppTextSize.meta,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Icon(
                  LucideIcons.volumeX,
                  size: AppIconSize.large,
                  color: colors.textSecondary,
                ),
                Expanded(
                  child: Slider(
                    value: _dragVolume ?? volume,
                    // Heard while dragging, like the desktop's.
                    onChangeStart: (v) {
                      setState(() => _dragVolume = v);
                      player.beginVolumeGesture(player.volume);
                    },
                    onChanged: (v) {
                      setState(() => _dragVolume = v);
                      player.setVolume(v);
                    },
                    onChangeEnd: (v) {
                      setState(() => _dragVolume = null);
                      player.endVolumeGesture(v);
                    },
                  ),
                ),
                Icon(
                  LucideIcons.volume2,
                  size: AppIconSize.large,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          const Divider(height: 1),
          if (active)
            option(
              SleepTimerOptions.turnOff,
              player.cancelSleepTimer,
              color: colors.danger,
            ),
          for (final t in SleepTimerOptions.times)
            option(t.label, () => player.setSleepTimer(t.value)),
          option(SleepTimerOptions.endOfTrack, player.setSleepAtTrackEnd),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Shuffle, Repeat and Timer under the queue.
class _QueueActions extends StatelessWidget {
  const _QueueActions();

  @override
  Widget build(BuildContext context) {
    final queue = context.watch<QueueStateModel>();
    final repeat = queue.repeatMode;
    final timerOn = context.select<PlayerStateModel, bool>(
      (p) => p.sleepRemaining != null || p.sleepAtTrackEnd,
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: _ActionTile(
                icon: LucideIcons.shuffle,
                label: tr.shuffle,
                on: queue.shuffleEnabled,
                onTap: () => queue.setShuffle(!queue.shuffleEnabled),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ActionTile(
                icon: repeat == RepeatMode.one
                    ? LucideIcons.repeat1
                    : LucideIcons.repeat,
                label: tr.repeat,
                on: !repeat.isOff,
                onTap: () => queue.setRepeat(repeat.next()),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ActionTile(
                icon: LucideIcons.timer,
                label: tr.timer,
                on: timerOn,
                onTap: () => showSleepTimerSheet(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = on ? playerAccent : Colors.white;
    return Semantics(
      toggled: on,
      button: true,
      child: Material(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: AppIconSize.large, color: color),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: TextStyle(color: color, fontSize: AppTextSize.meta),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

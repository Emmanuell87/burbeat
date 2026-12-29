// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of '../../player_controls.widget.dart';

/// Hit area of the timer, lyrics and queue buttons: tighter than the
/// default 40px so the icons sit closer together. (The expand toggle keeps
/// its default size: its wider gap after the volume is intended.)
const BoxConstraints _kUtilityButton = BoxConstraints.tightFor(
  width: 28,
  height: 28,
);

/// Right-side block: timer, lyrics, queue, volume, devices, miniplayer and
/// expand/minimize. [folded], the timer, the devices, the miniplayer and the
/// bubble are under one button.
class _UtilitiesBlock extends StatelessWidget {
  const _UtilitiesBlock({
    required this.colors,
    required this.folded,
    required this.showViewToggle,
    required this.isExpanded,
    required this.onToggleView,
    required this.state,
  });

  final CustomColors colors;
  final bool folded;
  final bool showViewToggle;
  final bool isExpanded;
  final VoidCallback? onToggleView;
  final PlayerStateModel state;

  @override
  Widget build(BuildContext context) {
    final panel = context.watch<ArtworkPanelModel>();
    final showLyrics = panel.showLyrics;
    final queueVisible = context.watch<QueuePanelModel>().visible;

    // Button appears active only when the player is open AND lyrics is on.
    final lyricsActive = showLyrics && !state.isMinimized;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!folded) _SleepTimerButton(state: state, colors: colors),
        // Lighter weight (300) picked by the user for these two.
        IconButton(
          tooltip: lyricsActive ? tr.hideLyrics : tr.showLyrics,
          icon: const Icon(LucideIcons300.micVocal, size: AppIconSize.small),
          color: lyricsActive ? colors.brand : colors.textPrimary,
          constraints: _kUtilityButton,
          padding: EdgeInsets.zero,
          onPressed: () => _onLyricsPressed(panel),
        ),
        IconButton(
          tooltip: tr.queue,
          // list-music is narrow; widened 15% so it doesn't look cramped.
          icon: Transform.scale(
            scaleX: 1.15,
            // 2px above the rest: its lines sit low in the glyph box, so at
            // the same size it looks smaller. (At 20 the middle line also
            // rendered thicker; check it whenever this size changes.)
            child: const Icon(
              LucideIcons300.listMusic,
              size: AppIconSize.action,
            ),
          ),
          color: queueVisible ? colors.brand : colors.textPrimary,
          constraints: _kUtilityButton,
          padding: EdgeInsets.zero,
          onPressed: () => context.read<QueuePanelModel>().toggle(),
        ),

        // Phones use their hardware buttons.
        // Controlling a phone: it has no volume in the app.
        if (PlayerStateModel.hasVolumeControl &&
            context.select<RemoteControl?, bool>(
              (r) => !(r?.isControlling ?? false) || r!.hasVolume,
            ))
          _VolumeControl(state: state, colors: colors),
        if (folded)
          _MoreButton(state: state, colors: colors)
        else ...[
          const DevicesButton(constraints: _kUtilityButton),
          if (AppWindow.isSupported)
            IconButton(
              tooltip: tr.miniplayer,
              icon: const Icon(
                LucideIcons300.pictureInPicture2,
                size: AppIconSize.small,
              ),
              color: colors.textPrimary,
              constraints: _kUtilityButton,
              padding: EdgeInsets.zero,
              onPressed: () => AppWindow.instance.setMini(true),
            ),
          if (AppWindow.isSupported)
            IconButton(
              tooltip: tr.bubble,
              icon: const Icon(
                LucideIcons300.circleDot,
                size: AppIconSize.small,
              ),
              color: colors.textPrimary,
              constraints: _kUtilityButton,
              padding: EdgeInsets.zero,
              onPressed: () => AppWindow.instance.setBubble(true),
            ),
        ],
        if (showViewToggle)
          IconButton(
            tooltip: isExpanded ? tr.minimize : tr.expand,
            icon: Icon(
              isExpanded ? LucideIcons.chevronDown : LucideIcons.chevronUp,
              size: AppIconSize.small,
            ),
            color: colors.textPrimary,
            visualDensity: VisualDensity.compact,
            onPressed: () {
              // Normal expand/minimize: forget lyrics-open state.
              panel.setOpenedByLyrics(false);
              onToggleView?.call();
            },
          ),
      ],
    );
  }
}

extension on _UtilitiesBlock {
  void _onLyricsPressed(ArtworkPanelModel panel) {
    final player = state;

    if (player.isMinimized) {
      // Player closed → open it directly in lyrics view.
      panel.setLyrics(true);
      panel.setOpenedByLyrics(true);
      player.toggleMinimized();
    } else if (panel.openedByLyrics) {
      // Was opened via lyrics → close player. The lyrics view is kept,
      // so reopening (by any button) shows lyrics again.
      panel.setOpenedByLyrics(false);
      player.toggleMinimized();
    } else {
      // Player already open normally → just toggle lyrics.
      panel.toggleLyrics();
    }
  }
}

class _SleepTimerButton extends StatelessWidget {
  final PlayerStateModel state;
  final CustomColors colors;

  const _SleepTimerButton({required this.state, required this.colors});

  @override
  Widget build(BuildContext context) {
    final timer = _SleepTimerMenu(state, colors);

    return PopupMenuButton<Object>(
      tooltip: timer.label,
      padding: EdgeInsets.zero,
      // Same hit area as the lyrics/queue buttons.
      style: IconButton.styleFrom(
        fixedSize: _kUtilityButton.biggest,
        minimumSize: _kUtilityButton.biggest,
        padding: EdgeInsets.zero,
      ),
      icon: Icon(
        LucideIcons.timer,
        size: AppIconSize.small,
        color: timer.active ? colors.brand : colors.textPrimary,
      ),
      onSelected: timer.pick,
      itemBuilder: (_) => timer.items(),
    );
  }
}

/// The sleep timer's menu, wherever it opens from.
class _SleepTimerMenu {
  _SleepTimerMenu(this.state, this.colors);

  final PlayerStateModel state;
  final CustomColors colors;

  // Menu values besides the times (a popup menu ignores null values).
  static const _endOfTrack = 'end';
  static const _off = 'off';

  bool get active => state.sleepRemaining != null || state.sleepAtTrackEnd;

  String get _status => SleepTimerOptions.status(
    remaining: state.sleepRemaining,
    atEnd: state.sleepAtTrackEnd,
  );

  String get label => active ? tr.sleepTimerIs(_status) : tr.sleepTimer;

  void pick(Object v) {
    if (v == _off) {
      state.cancelSleepTimer();
    } else if (v == _endOfTrack) {
      state.setSleepAtTrackEnd();
    } else if (v is Duration) {
      state.setSleepTimer(v);
    }
  }

  List<PopupMenuEntry<Object>> items() => [
    if (active) ...[
      MenuTile<Object>(
        enabled: false,
        height: 36,
        child: Text(
          _status,
          style: TextStyle(
            color: colors.brand,
            fontWeight: FontWeight.w600,
            fontSize: AppTextSize.meta,
          ),
        ),
      ),
      MenuTile<Object>(
        value: _off,
        child: Row(
          children: [
            Icon(
              LucideIcons.circleX,
              color: colors.danger,
              size: AppIconSize.action,
            ),
            const SizedBox(width: 8),
            Text(
              SleepTimerOptions.turnOff,
              style: TextStyle(color: colors.danger),
            ),
          ],
        ),
      ),
      const PopupMenuDivider(),
    ],
    for (final t in SleepTimerOptions.times)
      MenuTile<Object>(value: t.value, child: Text(t.label)),
    MenuTile<Object>(
      value: _endOfTrack,
      child: Text(SleepTimerOptions.endOfTrack),
    ),
  ];
}

enum _More { timer, devices, mini, bubble }

/// What doesn't fit in a narrow window. The timer and the devices open
/// their own menu in its place. Lit while one of them is on.
class _MoreButton extends StatefulWidget {
  const _MoreButton({required this.state, required this.colors});

  final PlayerStateModel state;
  final CustomColors colors;

  @override
  State<_MoreButton> createState() => _MoreButtonState();
}

class _MoreButtonState extends State<_MoreButton> {
  final _devices = MenuController();

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final timer = _SleepTimerMenu(widget.state, colors);
    final playingOn = context.select<RemoteControl?, String?>(
      (r) => r?.target?.name,
    );
    final hasDevices = DevicesButton.isAvailable(context);

    MenuTile<_More> row(
      _More value,
      IconData icon,
      String label, {
      bool on = false,
      bool opens = false,
    }) {
      final color = on ? colors.brand : colors.textPrimary;
      return MenuTile(
        value: value,
        child: Row(
          children: [
            Icon(icon, size: AppIconSize.small, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color),
              ),
            ),
            if (opens) ...[
              const SizedBox(width: 12),
              Icon(
                LucideIcons.chevronRight,
                size: AppIconSize.small,
                color: colors.textSecondary,
              ),
            ],
          ],
        ),
      );
    }

    return DevicesMenu(
      controller: _devices,
      child: PopupMenuButton<_More>(
        tooltip: tr.moreOptions,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          fixedSize: _kUtilityButton.biggest,
          minimumSize: _kUtilityButton.biggest,
          padding: EdgeInsets.zero,
        ),
        icon: Icon(
          LucideIcons.ellipsis,
          size: AppIconSize.small,
          color: timer.active || playingOn != null
              ? colors.brand
              : colors.textPrimary,
        ),
        onSelected: (v) => switch (v) {
          _More.timer => _openTimer(),
          _More.devices => _devices.open(),
          _More.mini => AppWindow.instance.setMini(true),
          _More.bubble => AppWindow.instance.setBubble(true),
        },
        itemBuilder: (_) => [
          row(
            _More.timer,
            LucideIcons.timer,
            timer.label,
            on: timer.active,
            opens: true,
          ),
          if (hasDevices)
            row(
              _More.devices,
              LucideIcons.monitorSmartphone,
              playingOn != null ? tr.playingOn(playingOn) : tr.playOn,
              on: playingOn != null,
              opens: true,
            ),
          row(_More.mini, LucideIcons300.pictureInPicture2, tr.miniplayer),
          row(_More.bubble, LucideIcons300.circleDot, tr.bubble),
        ],
      ),
    );
  }

  Future<void> _openTimer() async {
    final timer = _SleepTimerMenu(widget.state, widget.colors);
    final button = context.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final picked = await showMenu<Object>(
      context: context,
      position: RelativeRect.fromRect(
        button.localToGlobal(Offset.zero, ancestor: overlay) & button.size,
        Offset.zero & overlay.size,
      ),
      items: timer.items(),
    );
    if (picked != null) timer.pick(picked);
  }
}

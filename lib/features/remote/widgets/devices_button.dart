// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../player/state/immersive.model.dart';
import '../../player/state/player_state.model.dart';
import '../../sync/state/library_sync.dart';
import '../state/remote_control.dart';

/// "Play on": the devices music can play on (remote control). On the PC a
/// list under the button; on the phone ([sheet]) a sheet from the bottom.
/// Lit while this device controls another. Nothing without the shared
/// library (no other device to play on).
class DevicesButton extends StatefulWidget {
  const DevicesButton({
    super.key,
    this.sheet = false,
    this.color,
    this.activeColor,
    this.size = AppIconSize.small,
    this.constraints,
    this.showName = false,
  });

  /// The phone's way: a sheet instead of a list under the button.
  final bool sheet;
  final Color? color;
  final Color? activeColor;
  final double size;
  final BoxConstraints? constraints;

  /// Beside the icon, the name of the device controlled.
  final bool showName;

  /// Whether there may be other devices to play on.
  static bool isAvailable(BuildContext context) =>
      context.select<RemoteControl?, bool>((r) => r != null) &&
      context.select<LibrarySync?, bool>((s) => s?.isOn ?? false);

  @override
  State<DevicesButton> createState() => _DevicesButtonState();
}

class _DevicesButtonState extends State<DevicesButton> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final remote = context.watch<RemoteControl?>();
    if (!DevicesButton.isAvailable(context) || remote == null) {
      return const SizedBox.shrink();
    }
    final colors = Theme.of(context).extension<CustomColors>()!;
    final target = remote.target;
    final active = widget.activeColor ?? colors.brand;
    final color = target != null ? active : widget.color ?? colors.textPrimary;
    Widget button(VoidCallback onTap) {
      final icon = IconButton(
        tooltip: target != null ? tr.playingOn(target.name) : tr.playOn,
        icon: Icon(LucideIcons.monitorSmartphone, size: widget.size),
        color: color,
        constraints: widget.constraints,
        padding: widget.constraints != null ? EdgeInsets.zero : null,
        onPressed: onTap,
      );
      if (!widget.showName || target == null) return icon;
      return InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: IgnorePointer(child: icon)),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  target.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: active, fontSize: AppTextSize.meta),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (widget.sheet) {
      return button(() => _showSheet(context, colors));
    }
    return DevicesMenu(
      controller: _menu,
      child: button(() => _menu.isOpen ? _menu.close() : _menu.open()),
    );
  }

  Future<void> _showSheet(BuildContext context, CustomColors colors) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: colors.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheet) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DevicesList(onDone: () => Navigator.of(sheet).pop()),
      ),
    );
  }
}

/// The PC's list of devices, under [child] when [controller] opens it.
class DevicesMenu extends StatelessWidget {
  const DevicesMenu({super.key, required this.controller, required this.child});

  final MenuController controller;
  final Widget child;

  static const _listWidth = 280.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    // Open, it keeps the player's controls on the whole screen.
    final immersive = Provider.of<ImmersiveModel?>(context, listen: false);
    return MenuAnchor(
      controller: controller,
      onOpen: immersive?.hold,
      onClose: immersive?.release,
      alignmentOffset: const Offset(-_listWidth + 28, 6),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.panel),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      menuChildren: [
        SizedBox(
          width: _listWidth,
          child: DevicesList(onDone: controller.close),
        ),
      ],
      child: child,
    );
  }
}

/// The devices to play on, asked of the PC when it opens. Picking one
/// plays there ([RemoteControl.playOn]) and calls [onDone].
class DevicesList extends StatefulWidget {
  const DevicesList({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<DevicesList> createState() => _DevicesListState();
}

class _DevicesListState extends State<DevicesList> {
  late Future<List<RemoteDevice>> _devices;

  @override
  void initState() {
    super.initState();
    _devices = context.read<RemoteControl?>()!.devices();
  }

  Future<void> _pick(RemoteDevice d) async {
    final remote = context.read<RemoteControl?>()!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    widget.onDone();
    final why = await remote.playOn(d);
    if (why != null) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(why)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final remote = context.watch<RemoteControl?>()!;
    return FutureBuilder<List<RemoteDevice>>(
      future: _devices,
      builder: (context, snap) {
        final list = snap.data;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  tr.playOn,
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: AppTextSize.meta,
                  ),
                ),
              ),
              if (list == null)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else ...[
                for (final d in list) _row(d, remote, colors),
                if (!list.any((d) => !d.isMe))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Text(
                      tr.openOnOther,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: AppTextSize.meta,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _row(RemoteDevice d, RemoteControl remote, CustomColors colors) {
    final target = remote.target;
    final here = d.isMe ? target == null : target?.id == d.id;
    final color = here ? colors.brand : colors.textPrimary;
    final what = d.songTitle;
    final String subtitle;
    if (d.isMe) {
      subtitle = d.isPc ? tr.thisPc : tr.thisPhone;
    } else if (target?.id == d.id) {
      subtitle = tr.playingFromHere;
    } else if (what != null) {
      subtitle = d.playing ? tr.playingWhat(what) : tr.pausedWhat(what);
    } else {
      subtitle = tr.ready;
    }
    final player = context.watch<PlayerStateModel>();
    // The phone has no volume of its own in the app: the PC's is here.
    final volume =
        target?.id == d.id &&
        !PlayerStateModel.hasVolumeControl &&
        (player.remote?.hasVolume ?? false);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: remote.isBusy ? null : () => _pick(d),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(
                  d.isPc ? LucideIcons.monitor : LucideIcons.smartphone,
                  size: AppIconSize.touch,
                  color: color,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: color,
                          fontSize: AppTextSize.rowTitle,
                          fontWeight: here ? FontWeight.w600 : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: AppTextSize.rowSubtitle,
                        ),
                      ),
                    ],
                  ),
                ),
                if (here)
                  Icon(
                    LucideIcons.volume2,
                    size: AppIconSize.small,
                    color: colors.brand,
                  ),
              ],
            ),
          ),
        ),
        if (volume)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 16, 4),
            child: Row(
              children: [
                const SizedBox(width: 8),
                Icon(
                  LucideIcons.volume1,
                  size: AppIconSize.small,
                  color: colors.textSecondary,
                ),
                Expanded(
                  child: Slider(
                    value: player.volume.clamp(0.0, 1.0),
                    activeColor: colors.brand,
                    onChanged: player.setVolume,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// "Playing on <device>", in the accent, while this device controls
/// another; nothing otherwise.
class PlayingOnLabel extends StatelessWidget {
  const PlayingOnLabel({
    super.key,
    this.short = false,
    this.fontSize = AppTextSize.tiny,
    this.color,
  });

  /// "On <device>" (where room is short).
  final bool short;
  final double fontSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final target = context.select<RemoteControl?, RemoteDevice?>(
      (r) => r?.target,
    );
    if (target == null) return const SizedBox.shrink();
    final c = color ?? Theme.of(context).extension<CustomColors>()!.brand;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          target.isPc ? LucideIcons.monitor : LucideIcons.smartphone,
          size: fontSize + 1,
          color: c,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            short ? tr.onDevice(target.name) : tr.playingOn(target.name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c, fontSize: fontSize),
          ),
        ),
      ],
    );
  }
}

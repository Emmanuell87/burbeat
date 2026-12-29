// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/platform/form_factor.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/ui/menu_tile.dart';
import '../../../core/ui/options_sheet.dart';
import '../../library/widgets/song_actions.dart';
import '../../library/widgets/song_menu_button.dart';
import '../../library/widgets/song_options.dart';
import '../../queue/widgets/song_queue_menu.dart';
import '../state/playlists_model.dart';

/// The ⋮ menu of a song in a playlist: play next / add to queue, remove it
/// from the playlist. A popup on desktop; on the phone a sheet from the
/// bottom (see [playlistSongOptions]), which also adds it to a playlist.
class PlaylistSongMenuButton extends StatelessWidget {
  const PlaylistSongMenuButton({
    super.key,
    required this.song,
    required this.playlistId,
    required this.screenContext,
  });

  final Song song;
  final int playlistId;

  /// For the dialogs: a context that outlives a list row's (the screen's).
  final BuildContext screenContext;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final icon = Icon(
      LucideIcons300.ellipsisVertical,
      color: colors.textSecondary,
      size: AppIconSize.action,
    );
    if (FormFactor.isMobile) {
      return IconButton(
        tooltip: tr.moreOptions,
        icon: icon,
        onPressed: () => showSongSheet(
          screenContext,
          song,
          playlistSongOptions(screenContext, song, playlistId),
        ),
      );
    }
    return PopupMenuButton<String>(
      icon: icon,
      onSelected: (v) async {
        if (handleQueueMenu(screenContext, v, song)) return;
        if (v == 'remove') {
          await context.read<PlaylistsModel>().removeSong(playlistId, song.id!);
        } else if (v == 'update' && screenContext.mounted) {
          await updateSongDownload(screenContext, song);
        }
      },
      itemBuilder: (_) => [
        ...queueMenuItems(colors),
        ...updateDownloadMenuItems(screenContext, song, colors),
        MenuTile(
          value: 'remove',
          child: Row(
            children: [
              Icon(
                LucideIcons.squareMinus,
                color: colors.danger,
                size: AppIconSize.action,
              ),
              const SizedBox(width: 12),
              Text(
                tr.removeFromPlaylist,
                style: TextStyle(color: colors.danger),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A playlist song's options on the phone: queue, add to (another)
/// playlist, remove from this one.
List<SheetOption> playlistSongOptions(
  BuildContext context,
  Song song,
  int playlistId,
) => [
  ...songQueueOptions(context, song),
  addToPlaylistOption(context, song),
  ...updateDownloadOptions(context, song),
  SheetOption(
    icon: LucideIcons.squareMinus,
    label: tr.removeFromPlaylist,
    danger: true,
    onTap: () =>
        context.read<PlaylistsModel>().removeSong(playlistId, song.id!),
  ),
];

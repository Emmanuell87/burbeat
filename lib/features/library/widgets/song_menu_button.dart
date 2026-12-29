// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/platform/form_factor.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/ui/menu_tile.dart';
import '../../playlists/widgets/playlist_dialogs.dart';
import '../../queue/widgets/song_queue_menu.dart';
import 'song_actions.dart';
import 'song_options.dart';

/// "Update to Normal" (value "update") in a desktop menu, when [song] isn't
/// in the download quality chosen.
List<PopupMenuEntry<String>> updateDownloadMenuItems(
  BuildContext context,
  Song song,
  CustomColors colors,
) => [
  if (updateDownloadLabel(context, song) case final label?)
    MenuTile(
      value: 'update',
      child: Row(
        children: [
          Icon(
            LucideIcons.refreshCw,
            color: colors.textPrimary,
            size: AppIconSize.action,
          ),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: colors.textPrimary)),
        ],
      ),
    ),
];

/// A library song's ⋮ menu: play next / add to queue, add to playlist,
/// update its download's quality, edit its title and artist (local imports
/// only: downloads keep what the API gave them), delete it.
///
/// A popup on desktop; a sheet from the bottom on the phone.
class SongMenuButton extends StatelessWidget {
  const SongMenuButton({
    super.key,
    required this.song,
    required this.screenContext,
    this.iconColor,
  });

  final Song song;

  /// For the dialogs: a context that outlives a list row's (the screen's).
  final BuildContext screenContext;

  /// The ⋮ color (default: the secondary text color).
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final icon = Icon(
      LucideIcons300.ellipsisVertical,
      color: iconColor ?? colors.textSecondary,
      size: AppIconSize.action,
    );
    if (FormFactor.isMobile) {
      return IconButton(
        tooltip: tr.moreOptions,
        icon: icon,
        onPressed: () => showSongSheet(
          screenContext,
          song,
          song.id == null
              ? streamedSongOptions(screenContext, song)
              : librarySongOptions(screenContext, song),
        ),
      );
    }
    return PopupMenuButton<String>(
      icon: icon,
      onSelected: (v) {
        if (handleQueueMenu(screenContext, v, song)) return;
        if (v == 'playlist') {
          showAddToPlaylistDialog(screenContext, song);
        } else if (v == 'update') {
          updateSongDownload(screenContext, song);
        } else if (SharedSongAction.values
                .where((a) => a.value == v)
                .firstOrNull
            case final a?) {
          runSharedSongAction(screenContext, a, song);
        } else if (v == 'edit') {
          editSongMeta(screenContext, song);
        } else if (v == 'delete') {
          deleteSongWithConfirm(screenContext, song);
        }
      },
      itemBuilder: (_) => [
        ...queueMenuItems(colors),
        MenuTile(
          value: 'playlist',
          child: Row(
            children: [
              Icon(
                LucideIcons.squarePlus,
                color: colors.textPrimary,
                size: AppIconSize.action,
              ),
              const SizedBox(width: 12),
              Text(
                tr.addToPlaylist,
                style: TextStyle(color: colors.textPrimary),
              ),
            ],
          ),
        ),
        ...updateDownloadMenuItems(screenContext, song, colors),
        for (final a in sharedSongActions(screenContext, song))
          MenuTile(
            value: a.value,
            child: Row(
              children: [
                Icon(
                  a == SharedSongAction.download
                      ? LucideIcons.download
                      : LucideIcons.circleMinus,
                  color: colors.textPrimary,
                  size: AppIconSize.action,
                ),
                const SizedBox(width: 12),
                Text(a.label, style: TextStyle(color: colors.textPrimary)),
              ],
            ),
          ),
        if (song.isLocalImport)
          MenuTile(
            value: 'edit',
            child: Row(
              children: [
                Icon(
                  LucideIcons.pencil,
                  color: colors.textPrimary,
                  size: AppIconSize.action,
                ),
                const SizedBox(width: 12),
                Text(
                  tr.editMetadata,
                  style: TextStyle(color: colors.textPrimary),
                ),
              ],
            ),
          ),
        MenuTile(
          value: 'delete',
          child: Row(
            children: [
              Icon(
                LucideIcons.trash,
                color: colors.danger,
                size: AppIconSize.action,
              ),
              const SizedBox(width: 12),
              Text(
                deleteSongLabel(screenContext, song),
                style: TextStyle(color: colors.danger),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

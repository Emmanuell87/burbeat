// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';

import '../../core/l10n/language.dart';
import '../../core/models/song.dart';
import '../../core/platform/form_factor.dart';
import '../../core/theme/custom_colors.dart';
import '../../core/theme/icon_sizes.dart';
import '../../core/ui/menu_tile.dart';
import '../../core/ui/options_sheet.dart';
import '../downloads/state/song_downloads.dart';
import '../downloads/widgets/download_actions.dart';
import '../library/widgets/song_options.dart';
import '../playlists/widgets/playlist_dialogs.dart';
import '../search/models/search_result.dart';
import 'stream_actions.dart';

enum _Choice { next, queue, library, download, playlist }

/// A search result's ⋮ menu: play next, add to queue, add to the library
/// (without downloading it), download, add to playlist (downloads it first). A popup on desktop; a sheet from the
/// bottom on the phone.
class SearchResultMenuButton extends StatelessWidget {
  const SearchResultMenuButton({
    super.key,
    required this.result,
    required this.screenContext,
  });

  final SearchResult result;

  /// For the dialogs and downloads: a context that outlives a list row's.
  final BuildContext screenContext;

  void _run(_Choice choice) {
    final c = screenContext;
    if (!c.mounted) return;
    switch (choice) {
      case _Choice.next:
        queueSearchResult(c, result, next: true);
      case _Choice.queue:
        queueSearchResult(c, result, next: false);
      case _Choice.library:
        addToLibrary(c, _song());
      case _Choice.download:
        downloadWithMessage(
          c,
          SongDownloads.linkFor(result.youtubeId),
          song: result,
        );
      case _Choice.playlist:
        _addToPlaylist(c);
    }
  }

  /// The dialog downloads it first if it isn't in the library (without
  /// streaming it: nothing plays).
  Future<void> _addToPlaylist(BuildContext c) =>
      showAddToPlaylistDialog(c, _song());

  Song _song() => songOfResult(result);

  static Map<_Choice, (IconData, String)> get _labels => {
    _Choice.next: (LucideIcons.listStart, tr.playNext),
    _Choice.queue: (LucideIcons.listEnd, tr.addToQueue),
    _Choice.library: (LucideIcons.heartPlus, tr.addToLibrary),
    _Choice.download: (LucideIcons.download, tr.download),
    _Choice.playlist: (LucideIcons.squarePlus, tr.addToPlaylist),
  };

  List<_Choice> _choices(BuildContext context) => [
    _Choice.next,
    _Choice.queue,
    if (canAddToLibrary(context, _song())) _Choice.library,
    if (canDownloadStreamed(context, _song())) _Choice.download,
    _Choice.playlist,
  ];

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
        onPressed: () => showOptionsSheet(
          screenContext,
          header: SongSheetHeader(song: _song()),
          options: [
            for (final c in _choices(context))
              SheetOption(
                icon: _labels[c]!.$1,
                label: _labels[c]!.$2,
                onTap: () => _run(c),
              ),
          ],
        ),
      );
    }
    return PopupMenuButton<_Choice>(
      tooltip: tr.moreOptions,
      icon: icon,
      onSelected: _run,
      itemBuilder: (context) => [
        for (final c in _choices(context))
          MenuTile(
            value: c,
            child: Row(
              children: [
                Icon(
                  _labels[c]!.$1,
                  color: colors.textPrimary,
                  size: AppIconSize.action,
                ),
                const SizedBox(width: 12),
                Text(
                  _labels[c]!.$2,
                  style: TextStyle(color: colors.textPrimary),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

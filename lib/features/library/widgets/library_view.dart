// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/ui/content_layout.dart';
import '../../../core/ui/inset_column.dart';
import '../../queue/state/queue_state.model.dart';
import '../state/library_model.dart';
import 'library_toolbar.dart';
import 'song_actions.dart';
import 'song_menu_button.dart';
import 'song_tile.dart';

/// The library: toolbar (shuffle, count, filter, sort) and the songs, each
/// with its menu; swipe a row left to delete it.
class LibraryView extends StatelessWidget {
  const LibraryView({
    super.key,
    required this.filterController,
    required this.filterFocusNode,
    required this.scrollKey,
    required this.scrollController,
    required this.shortcutEnabled,
  });

  /// The filter field's text (kept by the shell).
  final TextEditingController filterController;
  final FocusNode filterFocusNode;

  /// Keys the list, so each visit keeps its own scroll offset.
  final Key scrollKey;

  /// The list's scroll controller (owned by the shell).
  final ScrollController scrollController;

  /// Whether Ctrl+F may open the filter now.
  final bool Function() shortcutEnabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final library = context.watch<LibraryModel>();
    // Dialogs need a context that outlives a list row's.
    final viewContext = context;
    if (library.songs.isEmpty) {
      return Center(
        child: Text(
          tr.noSongsDownloaded,
          style: TextStyle(color: colors.textSecondary),
        ),
      );
    }
    return InsetColumn(
      horizontal: ContentLayout.inset,
      children: [
        LibraryToolbar<LibrarySort>(
          colors: colors,
          actionIcon: LucideIcons.shuffle,
          actionLabel: tr.shuffleAll,
          onAction: () => context.read<QueueStateModel>().playShuffled(
            library.visibleSongs,
          ),
          count: tr.songs(library.visibleSongs.length),
          filterController: filterController,
          filterFocusNode: filterFocusNode,
          filterHint: tr.filterSongsHint(library.songs.length),
          onFilterChanged: library.setFilter,
          sort: library.sort,
          ascending: library.ascending,
          sortOptions: [
            (
              value: LibrarySort.dateAdded,
              label: tr.dateAdded,
              ascendingByDefault: false,
            ),
            (
              value: LibrarySort.title,
              label: tr.title,
              ascendingByDefault: true,
            ),
            (
              value: LibrarySort.artist,
              label: tr.artist,
              ascendingByDefault: true,
            ),
          ],
          onSort: (sort, ascending) =>
              library.setSort(sort, ascending: ascending),
          shortcutEnabled: shortcutEnabled,
        ),
        const ToolbarDivider(),
        Expanded(
          child: Builder(
            builder: (context) {
              final songs = library.visibleSongs;
              if (songs.isEmpty) {
                return Center(
                  child: Text(
                    tr.noMatches,
                    style: TextStyle(color: colors.textSecondary),
                  ),
                );
              }
              return ListView.builder(
                key: scrollKey,
                controller: scrollController,
                padding: ContentLayout.listPadding,
                itemCount: songs.length,
                itemBuilder: (context, index) {
                  final song = songs[index];
                  return Dismissible(
                    key: ValueKey('song-${song.youtubeId}-${song.id ?? 'na'}'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: colors.danger,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        LucideIcons.trash,
                        color: Colors.white,
                        size: AppIconSize.large,
                      ),
                    ),
                    confirmDismiss: (_) async {
                      await deleteSongWithConfirm(viewContext, song);
                      return false;
                    },
                    child: SongTile(
                      song: song,
                      onTap: () => context.read<QueueStateModel>().setBaseQueue(
                        songs,
                        startAt: index,
                      ),
                      trailing: SongMenuButton(
                        song: song,
                        screenContext: viewContext,
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

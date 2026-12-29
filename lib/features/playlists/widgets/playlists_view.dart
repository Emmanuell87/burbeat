// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../app/navigation/app_navigator.dart';
import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/ui/card_grid.dart';
import '../../../core/ui/content_layout.dart';
import '../../../core/ui/inset_column.dart';
import '../../../core/ui/menu_tile.dart';
import '../../library/widgets/library_toolbar.dart';
import '../state/playlists_model.dart';
import 'playlist_cover.dart';
import 'playlist_dialogs.dart';

/// The playlists: toolbar (new, count, filter, sort) and a grid of cards.
/// Tapping a card opens that playlist.
class PlaylistsView extends StatelessWidget {
  const PlaylistsView({
    super.key,
    required this.filterController,
    required this.filterFocusNode,
    required this.scrollKey,
    required this.shortcutEnabled,
  });

  /// The filter field's text (kept by the shell).
  final TextEditingController filterController;
  final FocusNode filterFocusNode;

  /// Keys the grid, so each visit keeps its own scroll offset.
  final Key scrollKey;

  /// Whether Ctrl+F may open the filter now.
  final bool Function() shortcutEnabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final model = context.watch<PlaylistsModel>();
    final nav = context.read<AppNavigator>();
    // Dialogs need a context that outlives a grid card's.
    final viewContext = context;
    final playlists = model.visiblePlaylists;
    return InsetColumn(
      horizontal: ContentLayout.inset,
      children: [
        LibraryToolbar<PlaylistSort>(
          colors: colors,
          actionIcon: LucideIcons.plus,
          actionLabel: tr.newPlaylist,
          onAction: () async {
            final name = await showCreatePlaylistDialog(viewContext);
            if (name == null || !viewContext.mounted) return;
            await model.create(name);
          },
          count: tr.playlistCount(playlists.length),
          filterController: filterController,
          filterFocusNode: filterFocusNode,
          filterHint: tr.filterPlaylistsHint(model.playlists.length),
          onFilterChanged: model.setFilter,
          sort: model.sort,
          ascending: model.ascending,
          sortOptions: [
            (
              value: PlaylistSort.dateCreated,
              label: tr.dateCreated,
              ascendingByDefault: false,
            ),
            (
              value: PlaylistSort.name,
              label: tr.name,
              ascendingByDefault: true,
            ),
            (
              value: PlaylistSort.songCount,
              label: tr.songCount,
              ascendingByDefault: false,
            ),
          ],
          onSort: (sort, ascending) =>
              model.setSort(sort, ascending: ascending),
          shortcutEnabled: shortcutEnabled,
        ),
        const ToolbarDivider(),
        Expanded(
          child: playlists.isEmpty
              ? Center(
                  child: Text(
                    model.playlists.isEmpty ? tr.noPlaylistsYet : tr.noMatches,
                    style: TextStyle(color: colors.textSecondary),
                  ),
                )
              // Adaptive grid: cards (square cover + fixed text strip) as big
              // as they can be with two full rows visible, in whole columns
              // that fill the row (see cardGridFor).
              : LayoutBuilder(
                  builder: (context, constraints) {
                    const spacing = 12.0;
                    const textHeight = 52.0;
                    // Room inside the list padding, so two rows fit
                    // without a few px of scroll.
                    final grid = cardGridFor(
                      constraints.maxWidth -
                          ContentLayout.listPadding.horizontal,
                      height:
                          constraints.maxHeight -
                          ContentLayout.listPadding.vertical,
                      textHeight: textHeight,
                      spacing: spacing,
                      // Trying 2x2 at the minimum window: cards keep their
                      // size and the grid is centered (true = 3x2 filling
                      // the row).
                      fillRow: false,
                    );
                    return GridView.builder(
                      key: scrollKey,
                      padding: ContentLayout.listPadding.add(
                        EdgeInsets.symmetric(horizontal: grid.leftover / 2),
                      ),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: grid.columns,
                        crossAxisSpacing: spacing,
                        mainAxisSpacing: spacing,
                        mainAxisExtent: grid.cardWidth + textHeight,
                      ),
                      itemCount: playlists.length,
                      itemBuilder: (context, index) {
                        final pl = playlists[index];
                        return Card(
                          color: colors.surface,
                          margin: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            // Faint light edge: keeps dark covers from
                            // melting into the dark panel (light covers
                            // already stand out on their own).
                            side: BorderSide(
                              color: colors.textPrimary.withValues(alpha: 0.08),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            mouseCursor: WidgetStateMouseCursor.clickable,
                            onTap: () => nav.go(
                              NavEntry(AppRoute.playlists, playlistId: pl.id),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AspectRatio(
                                  aspectRatio: 1,
                                  child: PlaylistCover(
                                    art: pl.coverImages,
                                    fallbackColor: playlistColor(
                                      pl.id ?? index,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      0,
                                      4,
                                      0,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                pl.name,
                                                style: TextStyle(
                                                  color: colors.textPrimary,
                                                  fontWeight: FontWeight.w500,
                                                  fontSize:
                                                      AppTextSize.compactTitle,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              if (pl.songCount != null)
                                                Text(
                                                  tr.songs(pl.songCount!),
                                                  style: TextStyle(
                                                    color: colors.textSecondary,
                                                    fontSize: AppTextSize.tiny,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                            ],
                                          ),
                                        ),
                                        // Compact (32px, not 48) so the text
                                        // keeps room on narrow cards.
                                        SizedBox.square(
                                          dimension: 32,
                                          child: PopupMenuButton<String>(
                                            icon: Icon(
                                              LucideIcons.ellipsisVertical,
                                              color: colors.textSecondary,
                                              size: AppIconSize.action,
                                            ),
                                            padding: EdgeInsets.zero,
                                            onSelected: (v) async {
                                              if (v == 'delete') {
                                                await deletePlaylistWithConfirm(
                                                  viewContext,
                                                  pl,
                                                );
                                              }
                                            },
                                            itemBuilder: (_) => [
                                              MenuTile(
                                                value: 'delete',
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      LucideIcons.trash,
                                                      color: colors.danger,
                                                      size: AppIconSize.action,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      tr.delete,
                                                      style: TextStyle(
                                                        color: colors.danger,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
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

/// A muted, dark-theme-friendly color for a playlist without artwork.
/// Uses the golden angle (137.5°) so consecutive IDs get distinct hues.
Color playlistColor(int id) =>
    HSLColor.fromAHSL(1.0, (id * 137.508) % 360, 0.45, 0.32).toColor();

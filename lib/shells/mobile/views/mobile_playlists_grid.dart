// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of 'mobile_library_view.dart';

// The Playlists chip of Library: its bar and the grid of covers.

/// How many playlists and their order.
class _PlaylistsBar extends StatelessWidget {
  const _PlaylistsBar({required this.colors, this.chips});

  final CustomColors colors;
  final Widget? chips;

  @override
  Widget build(BuildContext context) {
    final model = context.watch<PlaylistsModel>();
    final playlists = model.visiblePlaylists;
    return _ListBar<PlaylistSort>(
      count: tr.playlistCount(playlists.length),
      sort: model.sort,
      ascending: model.ascending,
      options: [
        (
          value: PlaylistSort.dateCreated,
          label: tr.dateCreated,
          ascendingByDefault: false,
        ),
        (value: PlaylistSort.name, label: tr.name, ascendingByDefault: true),
        (
          value: PlaylistSort.songCount,
          label: tr.songCount,
          ascendingByDefault: false,
        ),
      ],
      onSort: (sort, ascending) => model.setSort(sort, ascending: ascending),
      colors: colors,
      chips: chips,
    );
  }
}

/// The playlists as covers (a sliver): two per row, as many as fit at about
/// that size in landscape.
class _PlaylistsGrid extends StatelessWidget {
  const _PlaylistsGrid({required this.onNew, required this.colors});

  final VoidCallback onNew;
  final CustomColors colors;

  static const double _gap = 14;

  /// A cover's narrowest with more than two per row.
  static const double _minCover = 130;

  @override
  Widget build(BuildContext context) {
    final model = context.watch<PlaylistsModel>();
    final playlists = model.visiblePlaylists;
    final filtered = model.filter.isNotEmpty;
    if (filtered && playlists.isEmpty) return _Empty(tr.noMatches, colors);
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.crossAxisExtent;
          final columns = landscape
              ? ((width + _gap) / (_minCover + _gap)).floor().clamp(2, 8)
              : 2;
          final tile = (width - _gap * (columns - 1)) / columns;
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: _gap,
              mainAxisSpacing: 16,
              // The square cover plus name and count below.
              mainAxisExtent: tile + 48,
            ),
            // The last cell creates a playlist (not while filtering).
            itemCount: playlists.length + (filtered ? 0 : 1),
            itemBuilder: (context, i) => i < playlists.length
                ? _PlaylistCell(
                    playlist: playlists[i],
                    index: i,
                    colors: colors,
                  )
                : _NewPlaylistCell(onTap: onNew, colors: colors),
          );
        },
      ),
    );
  }
}

class _PlaylistCell extends StatelessWidget {
  const _PlaylistCell({
    required this.playlist,
    required this.index,
    required this.colors,
  });

  final Playlist playlist;
  final int index;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      borderRadius: BorderRadius.circular(8),
      onTap: () => context.read<AppNavigator>().go(
        NavEntry(AppRoute.playlists, playlistId: playlist.id),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: PlaylistCover(
                art: playlist.coverImages,
                fallbackColor: playlistColor(playlist.id ?? index),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            playlist.name,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: AppTextSize.body,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            tr.songs(playlist.songCount ?? 0),
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: AppTextSize.meta,
            ),
          ),
        ],
      ),
    );
  }
}

class _NewPlaylistCell extends StatelessWidget {
  const _NewPlaylistCell({required this.onTap, required this.colors});

  final VoidCallback onTap;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF4A4452), width: 1.5),
              ),
              child: Icon(
                LucideIcons.plus,
                size: AppIconSize.artLarge,
                color: colors.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr.newPlaylist,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: AppTextSize.body,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

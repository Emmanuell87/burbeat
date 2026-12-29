// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/playlist.dart';
import '../../../core/models/song.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/ui/content_layout.dart';
import '../../../core/ui/menu_tile.dart';
import '../../library/widgets/song_tile.dart';
import '../../player/widgets/artwork_tint.dart';
import '../../queue/state/queue_state.model.dart';
import '../state/playlists_model.dart';
import 'add_songs.dart';
import 'edit_playlist_details.dart';
import 'playlist_cover.dart';
import 'playlist_dialogs.dart';
import 'playlist_song_menu_button.dart';
import 'playlists_view.dart' show playlistColor;

/// The open playlist ([PlaylistsModel.open]) on the desktop. On top, a band
/// in its cover's color (as on the phone) with the cover, "Playlist", the
/// big name, the description and "24 songs · 1 h 12 min"; it fades into
/// play, shuffle, its menu (edit details, delete) and "Edit details". Then
/// its songs, numbered, under a "# · Title · length" header. All of it
/// scrolls together. Clicking the cover or the name edits the details.
class PlaylistDetailView extends StatelessWidget {
  const PlaylistDetailView({super.key, required this.scrollKey});

  /// Keys the list, so each visit keeps its own scroll offset.
  final Key scrollKey;

  static const double _cover = 184;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final playlists = context.watch<PlaylistsModel>();
    // Dialogs need a context that outlives a list row's.
    final viewContext = context;
    final open = playlists.open!;
    // Counts and covers come from the list (refreshed after changes).
    final pl = playlists.byId(open.id ?? -1) ?? open;
    final songs = playlists.openSongs;
    final queue = context.read<QueueStateModel>();
    void edit() => showEditPlaylistDetails(viewContext, pl);

    return ArtworkTint(
      artPath: pl.coverImages.firstOrNull,
      fallback: Color.lerp(playlistColor(pl.id ?? 0), colors.panel, 0.55)!,
      tone: 22,
      builder: (tint) => CustomScrollView(
        key: scrollKey,
        slivers: [
          SliverToBoxAdapter(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    tint,
                    Color.lerp(tint, colors.panel, 0.35)!,
                    colors.panel,
                  ],
                  stops: const [0, 0.62, 1],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(playlist: pl, songs: songs, onEdit: edit),
                    const SizedBox(height: 24),
                    _Actions(
                      empty: songs.isEmpty,
                      onPlay: () => queue.setBaseQueue(
                        songs,
                        from: (kind: 'Playlist', name: pl.name),
                      ),
                      onShuffle: () => queue.playShuffled(songs),
                      onEdit: edit,
                      onAddSongs: () =>
                          showAddSongs(viewContext, pl.id!, pl.name),
                      onDelete: () =>
                          deletePlaylistWithConfirm(viewContext, pl),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (songs.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Text(
                    tr.noSongsInPlaylist,
                    style: TextStyle(color: colors.textSecondary),
                  ),
                ),
              ),
            )
          else ...[
            const SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: ContentLayout.inset),
              sliver: SliverToBoxAdapter(child: _ColumnsHeader()),
            ),
            SliverPadding(
              padding: ContentLayout.listPadding.copyWith(top: 8),
              sliver: SliverList.builder(
                itemCount: songs.length,
                itemBuilder: (context, index) {
                  final song = songs[index];
                  return SongTile(
                    song: song,
                    number: index + 1,
                    onTap: () => queue.setBaseQueue(
                      songs,
                      startAt: index,
                      from: (kind: 'Playlist', name: pl.name),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: _ColumnsHeader.lengthWidth,
                          child: Text(
                            song.duration > 0 ? clockLabel(song.duration) : '',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: AppTextSize.meta,
                            ),
                          ),
                        ),
                        const SizedBox(width: _ColumnsHeader.gap),
                        PlaylistSongMenuButton(
                          song: song,
                          playlistId: pl.id!,
                          screenContext: viewContext,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The cover, then "Playlist", the name, the description and the counts.
class _Header extends StatelessWidget {
  const _Header({
    required this.playlist,
    required this.songs,
    required this.onEdit,
  });

  final Playlist playlist;
  final List<Song> songs;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final seconds = songs.fold<int>(0, (sum, s) => sum + s.duration);
    final meta = [
      tr.songs(songs.length),
      if (seconds > 0) lengthLabel(seconds),
    ].join(' · ');
    final description = playlist.description;
    // Over the band: light, a bit see-through for the secondary lines.
    final soft = colors.textPrimary.withValues(alpha: 0.75);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _Clickable(
          tooltip: tr.editDetails,
          onTap: onEdit,
          child: Container(
            width: PlaylistDetailView._cover,
            height: PlaylistDetailView._cover,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 32,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: PlaylistCover(
              art: playlist.coverImages,
              fallbackColor: playlistColor(playlist.id ?? 0),
            ),
          ),
        ),
        const SizedBox(width: 24),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr.playlist,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: AppTextSize.meta,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              _Clickable(onTap: onEdit, child: _Name(playlist.name)),
              if (description != null) ...[
                const SizedBox(height: 8),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: soft, fontSize: AppTextSize.body),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                meta,
                style: TextStyle(color: soft, fontSize: AppTextSize.meta),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The name as big as it fits on one line; a longer one steps down and
/// takes up to two.
class _Name extends StatelessWidget {
  const _Name(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    TextStyle style(double size) => TextStyle(
      color: colors.textPrimary,
      fontSize: size,
      fontWeight: FontWeight.w800,
      height: 1.1,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final big = TextPainter(
          text: TextSpan(text: name, style: style(AppTextSize.heroTitle)),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final fits = !big.didExceedMaxLines;
        big.dispose();
        return Text(
          name,
          maxLines: fits ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: style(
            fits ? AppTextSize.heroTitle : AppTextSize.heroTitleLong,
          ),
        );
      },
    );
  }
}

/// A pointer cursor and a tap; with [tooltip], a hint too.
class _Clickable extends StatelessWidget {
  const _Clickable({required this.onTap, required this.child, this.tooltip});

  final VoidCallback onTap;
  final Widget child;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final clickable = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: child),
    );
    return tooltip == null
        ? clickable
        : Tooltip(message: tooltip!, child: clickable);
  }
}

/// Play, shuffle, the playlist's menu, "Add songs" and "Edit details".
class _Actions extends StatelessWidget {
  const _Actions({
    required this.empty,
    required this.onPlay,
    required this.onShuffle,
    required this.onEdit,
    required this.onAddSongs,
    required this.onDelete,
  });

  final bool empty;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;
  final VoidCallback onEdit;
  final VoidCallback onAddSongs;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return Row(
      children: [
        Material(
          color: empty ? colors.brand.withValues(alpha: 0.4) : colors.brand,
          shape: const CircleBorder(),
          child: Tooltip(
            message: tr.play,
            excludeFromSemantics: true, // the icon says it
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              customBorder: const CircleBorder(),
              onTap: empty ? null : onPlay,
              child: SizedBox.square(
                dimension: 52,
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: AppIconSize.roundPlay,
                  color: Colors.white,
                  semanticLabel: tr.play,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        IconButton(
          icon: const Icon(LucideIcons.shuffle, size: AppIconSize.topBar),
          color: colors.textSecondary,
          tooltip: tr.shuffle,
          onPressed: empty ? null : onShuffle,
        ),
        PopupMenuButton<String>(
          tooltip: tr.playlistOptions,
          icon: Icon(
            LucideIcons.ellipsis,
            color: colors.textSecondary,
            size: AppIconSize.topBar,
          ),
          onSelected: (v) {
            if (v == 'edit') onEdit();
            if (v == 'delete') onDelete();
          },
          itemBuilder: (_) => [
            MenuTile(
              value: 'edit',
              child: Row(
                children: [
                  Icon(
                    LucideIcons.pencil,
                    color: colors.textPrimary,
                    size: AppIconSize.action,
                  ),
                  const SizedBox(width: 8),
                  Text(tr.editDetails),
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
                  const SizedBox(width: 8),
                  Text(tr.delete, style: TextStyle(color: colors.danger)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: onAddSongs,
          icon: const Icon(LucideIcons.plus, size: AppIconSize.action),
          label: Text(tr.addSongs),
          style: _pill(colors),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: onEdit,
          icon: const Icon(LucideIcons.pencil, size: AppIconSize.action),
          label: Text(tr.editDetails),
          style: _pill(colors),
        ),
      ],
    );
  }

  ButtonStyle _pill(CustomColors colors) => OutlinedButton.styleFrom(
    foregroundColor: colors.textPrimary,
    side: BorderSide(color: colors.textPrimary.withValues(alpha: 0.3)),
    shape: const StadiumBorder(),
    textStyle: const TextStyle(
      fontSize: AppTextSize.meta,
      fontWeight: FontWeight.w600,
    ),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    visualDensity: VisualDensity.compact,
  );
}

/// "#", "Title" and a clock over the song rows, lined up with their
/// number, art and length; a line under it.
class _ColumnsHeader extends StatelessWidget {
  const _ColumnsHeader();

  /// Width of the length column, in the header and in each row.
  static const double lengthWidth = 48;

  /// Space between the length and the row's menu.
  static const double gap = 4;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final style = TextStyle(
      color: colors.textSecondary,
      fontSize: AppTextSize.meta,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.textPrimary.withValues(alpha: 0.1)),
        ),
      ),
      child: ListTile(
        // Same padding and slots as a song row, so the columns line up.
        dense: true,
        minTileHeight: 32,
        enabled: false,
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: SongTile.numberWidth,
              child: Text('#', textAlign: TextAlign.right, style: style),
            ),
            const SizedBox(width: 16),
          ],
        ),
        title: Text(tr.title, style: style),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: lengthWidth,
              child: Align(
                alignment: Alignment.centerRight,
                child: Icon(
                  LucideIcons.clock3,
                  size: AppIconSize.action,
                  color: colors.textSecondary,
                  semanticLabel: tr.length,
                ),
              ),
            ),
            const SizedBox(width: gap),
            // Holds the place of the rows' menu button.
            Visibility(
              visible: false,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: IconButton(
                onPressed: null,
                icon: Icon(
                  LucideIcons300.ellipsisVertical,
                  size: AppIconSize.action,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

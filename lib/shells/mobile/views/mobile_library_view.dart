// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../app/navigation/app_navigator.dart';
import '../../../core/l10n/language.dart';
import '../../../core/models/playlist.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../features/downloads/widgets/download_actions.dart';
import '../../../features/library/state/library_model.dart';
import '../../../features/library/widgets/library_toolbar.dart';
import '../../../features/library/widgets/song_actions.dart';
import '../../../features/library/widgets/song_menu_button.dart';
import '../../../features/library/widgets/song_options.dart';
import '../../../features/library/widgets/song_tile.dart';
import '../../../features/playlists/state/playlists_model.dart';
import '../../../features/playlists/widgets/playlist_cover.dart';
import '../../../features/playlists/widgets/playlist_dialogs.dart';
import '../../../features/playlists/widgets/playlists_view.dart';
import '../../../features/queue/state/queue_state.model.dart';
import '../pinned_bar.dart';

part 'mobile_playlists_grid.dart';

/// Library on the phone: the title with filter and import / new playlist,
/// chips to switch between Songs and Playlists, then the shuffle button,
/// count and sort, and the songs (each with its ⋮ menu; swipe left to
/// delete) or the playlists as a grid of covers.
///
/// Scrolling takes the title away and keeps the chips on top. In landscape
/// they share their row with the shuffle button, count and sort, which stay
/// too; while filtering, the field takes that row (there's little height).
///
/// Songs is the Library section, Playlists the Playlists one: the chips
/// move between them in the navigation history.
class MobileLibraryView extends StatefulWidget {
  const MobileLibraryView({
    super.key,
    required this.showPlaylists,
    required this.scrollKey,
  });

  final bool showPlaylists;

  /// Keys the list, so each visit keeps its own scroll offset.
  final Key scrollKey;

  @override
  State<MobileLibraryView> createState() => _MobileLibraryViewState();
}

class _MobileLibraryViewState extends State<MobileLibraryView> {
  static const double _inset = 16;
  static const _chipFill = Color(0xFF1E1A22);

  late final LibraryModel _library;
  late final PlaylistsModel _playlists;
  final _filter = TextEditingController();
  final _filterFocus = FocusNode();

  /// Whether the filter field is open (it stays open while it has text).
  bool _filtering = false;

  @override
  void initState() {
    super.initState();
    _library = context.read<LibraryModel>();
    _playlists = context.read<PlaylistsModel>();
    _syncFilter();
  }

  @override
  void didUpdateWidget(MobileLibraryView old) {
    super.didUpdateWidget(old);
    if (old.showPlaylists != widget.showPlaylists) _syncFilter();
  }

  @override
  void dispose() {
    _filter.dispose();
    _filterFocus.dispose();
    super.dispose();
  }

  /// The field shows the filter of the list on screen (each list keeps
  /// its own).
  void _syncFilter() {
    final text = widget.showPlaylists ? _playlists.filter : _library.filter;
    _filter.text = text;
    _filtering = text.isNotEmpty;
  }

  void _setFilter(String text) => widget.showPlaylists
      ? _playlists.setFilter(text)
      : _library.setFilter(text);

  void _toggleFilter() {
    if (_filtering) {
      _closeFilter();
    } else {
      setState(() => _filtering = true);
      _filterFocus.requestFocus();
    }
  }

  void _closeFilter() {
    _filter.clear();
    _setFilter('');
    _filterFocus.unfocus();
    setState(() => _filtering = false);
  }

  Future<void> _newPlaylist() async {
    final name = await showCreatePlaylistDialog(context);
    if (name == null || !mounted) return;
    await _playlists.create(name);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final nav = context.read<AppNavigator>();
    final playlistsShown = widget.showPlaylists;
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    final title = Padding(
      padding: EdgeInsets.fromLTRB(_inset, landscape ? 4 : 20, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              tr.library,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: AppTextSize.pageTitle,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            tooltip: playlistsShown ? tr.filterPlaylists : tr.filterLibrary,
            onPressed: _toggleFilter,
            icon: Icon(
              LucideIcons.search,
              size: AppIconSize.touch,
              color: _filtering ? colors.secondary : colors.textPrimary,
            ),
          ),
          IconButton(
            tooltip: playlistsShown ? tr.newPlaylist : tr.importAFile,
            onPressed: playlistsShown
                ? _newPlaylist
                : () => importFileWithMessage(context),
            icon: Icon(
              playlistsShown ? LucideIcons.plus : LucideIcons.folderOpen,
              size: AppIconSize.touch,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
    final chips = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Chip(
          label: tr.songsTab,
          selected: !playlistsShown,
          onTap: () => nav.goTo(AppRoute.library),
          colors: colors,
        ),
        const SizedBox(width: 8),
        _Chip(
          label: tr.playlists,
          selected: playlistsShown,
          onTap: () => nav.goTo(AppRoute.playlists),
          colors: colors,
        ),
      ],
    );
    final bar = playlistsShown
        ? _PlaylistsBar(colors: colors, chips: landscape ? chips : null)
        : _SongsBar(colors: colors, chips: landscape ? chips : null);

    return CustomScrollView(
      key: widget.scrollKey,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(child: title),
        if (landscape)
          PinnedBar(
            child: _filtering
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(_inset, 4, _inset, 4),
                    child: _filterField(colors),
                  )
                : bar,
          )
        else ...[
          PinnedBar(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(_inset, 8, _inset, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  chips,
                  if (_filtering)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: _filterField(colors),
                    ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(child: bar),
        ],
        playlistsShown
            ? _PlaylistsGrid(onNew: _newPlaylist, colors: colors)
            : _SongsList(colors: colors),
        // Room after the last row (and over the system's gesture area).
        SliverToBoxAdapter(
          child: SizedBox(height: 16 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
  }

  Widget _filterField(CustomColors colors) => SizedBox(
    height: 44,
    child: TextField(
      controller: _filter,
      focusNode: _filterFocus,
      onChanged: _setFilter,
      textInputAction: TextInputAction.done,
      style: TextStyle(
        color: colors.textPrimary,
        fontSize: AppTextSize.rowTitle,
      ),
      cursorColor: colors.secondary,
      decoration: InputDecoration(
        hintText: widget.showPlaylists
            ? tr.filterPlaylists
            : tr.filterByTitleOrArtist,
        hintStyle: TextStyle(color: colors.textSecondary),
        filled: true,
        fillColor: _chipFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        suffixIcon: IconButton(
          tooltip: tr.closeFilter,
          onPressed: _closeFilter,
          icon: Icon(
            LucideIcons.x,
            size: AppIconSize.action,
            color: colors.textSecondary,
          ),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide.none,
        ),
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.colors,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.brand : _MobileLibraryViewState._chipFill,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          borderRadius: BorderRadius.circular(17),
          onTap: selected ? null : onTap,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontSize: AppTextSize.body,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The count and sort row of a list (with an optional button first), after
/// the Songs / Playlists [chips] when they share the row.
class _ListBar<S> extends StatelessWidget {
  const _ListBar({
    required this.count,
    required this.sort,
    required this.ascending,
    required this.options,
    required this.onSort,
    required this.colors,
    this.leading,
    this.chips,
  });

  final String count;
  final S sort;
  final bool ascending;
  final List<SortOption<S>> options;
  final void Function(S sort, bool ascending) onSort;
  final CustomColors colors;
  final Widget? leading;
  final Widget? chips;

  @override
  Widget build(BuildContext context) {
    final current = options.firstWhere((o) => o.value == sort);
    final style = TextStyle(
      color: colors.textSecondary,
      fontSize: AppTextSize.meta,
    );
    return Padding(
      padding: chips != null
          ? const EdgeInsets.fromLTRB(16, 2, 4, 2)
          : const EdgeInsets.fromLTRB(16, 4, 4, 6),
      child: Row(
        children: [
          Expanded(
            // All of it fits in an ordinary phone; on a narrower one, or with
            // large system text, it slides sideways.
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (chips != null) ...[chips!, const SizedBox(width: 16)],
                  if (leading != null) ...[leading!, const SizedBox(width: 10)],
                  Text(count, style: style),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
          PopupMenuButton<S>(
            tooltip: tr.sortedBy(current.label, ascending: ascending),
            position: PopupMenuPosition.under,
            onSelected: (value) {
              if (value == sort) {
                onSort(value, !ascending); // again: flip
              } else {
                final o = options.firstWhere((o) => o.value == value);
                onSort(value, o.ascendingByDefault);
              }
            },
            itemBuilder: (_) => [
              for (final o in options)
                PopupMenuItem(
                  value: o.value,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          o.label,
                          style: o.value == sort
                              ? TextStyle(
                                  color: colors.secondary,
                                  fontWeight: FontWeight.w600,
                                )
                              : null,
                        ),
                      ),
                      if (o.value == sort)
                        Icon(
                          ascending
                              ? LucideIcons.arrowUp
                              : LucideIcons.arrowDown,
                          size: AppIconSize.small,
                          color: colors.secondary,
                        ),
                    ],
                  ),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(current.label, style: style),
                  const SizedBox(width: 4),
                  Icon(
                    ascending ? LucideIcons.arrowUp : LucideIcons.arrowDown,
                    size: AppIconSize.small,
                    color: colors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shuffle all, how many songs and their order.
class _SongsBar extends StatelessWidget {
  const _SongsBar({required this.colors, this.chips});

  static const _shuffleFill = Color(0xFFCE93D8);
  static const _shuffleText = Color(0xFF1B0B20);

  final CustomColors colors;
  final Widget? chips;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryModel>();
    final songs = library.visibleSongs;
    // Nothing to play or sort: only the chips, if they go here.
    if (library.songs.isEmpty) return _ChipsOnly(chips);
    return _ListBar<LibrarySort>(
      leading: Material(
        color: _shuffleFill,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          borderRadius: BorderRadius.circular(17),
          onTap: songs.isEmpty
              ? null
              : () => context.read<QueueStateModel>().playShuffled(
                  songs,
                  from: (kind: 'Library', name: 'Songs'),
                ),
          child: SizedBox(
            height: 34,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.shuffle,
                    size: AppIconSize.small,
                    color: _shuffleText,
                  ),
                  SizedBox(width: 6),
                  Text(
                    tr.shuffleAll,
                    style: TextStyle(
                      color: _shuffleText,
                      fontSize: AppTextSize.meta,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      count: tr.songs(songs.length),
      sort: library.sort,
      ascending: library.ascending,
      options: [
        (
          value: LibrarySort.dateAdded,
          label: tr.dateAdded,
          ascendingByDefault: false,
        ),
        (value: LibrarySort.title, label: tr.title, ascendingByDefault: true),
        (value: LibrarySort.artist, label: tr.artist, ascendingByDefault: true),
      ],
      onSort: (sort, ascending) => library.setSort(sort, ascending: ascending),
      colors: colors,
      chips: chips,
    );
  }
}

/// The chips alone in their row, or nothing.
class _ChipsOnly extends StatelessWidget {
  const _ChipsOnly(this.chips);

  final Widget? chips;

  @override
  Widget build(BuildContext context) => chips == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Align(alignment: Alignment.centerLeft, child: chips),
        );
}

/// The library's songs (a sliver).
class _SongsList extends StatelessWidget {
  const _SongsList({required this.colors});

  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryModel>();
    // Dialogs need a context that outlives a list row's.
    final screenContext = context;
    final songs = library.visibleSongs;
    if (library.songs.isEmpty) {
      return _Empty(tr.noSongsDownloadedPhone, colors);
    }
    if (songs.isEmpty) return _Empty(tr.noMatches, colors);
    return SliverPadding(
      padding: const EdgeInsets.only(left: 8),
      sliver: SliverList.builder(
        itemCount: songs.length,
        itemBuilder: (context, i) {
          final song = songs[i];
          return Dismissible(
            key: ValueKey('song-${song.youtubeId}-${song.id}'),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              color: colors.danger,
              child: const Icon(
                LucideIcons.trash,
                color: Colors.white,
                size: AppIconSize.large,
              ),
            ),
            confirmDismiss: (_) async {
              await deleteSongWithConfirm(screenContext, song);
              return false;
            },
            child: SongTile(
              song: song,
              artSize: 48,
              onTap: () => context.read<QueueStateModel>().setBaseQueue(
                songs,
                startAt: i,
                from: (kind: 'Library', name: 'Songs'),
              ),
              onLongPress: () => showSongSheet(
                screenContext,
                song,
                librarySongOptions(screenContext, song),
              ),
              trailing: SongMenuButton(
                song: song,
                screenContext: screenContext,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A message in place of the list (a sliver).
class _Empty extends StatelessWidget {
  const _Empty(this.message, this.colors);

  final String message;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(message, style: TextStyle(color: colors.textSecondary)),
    ),
  );
}

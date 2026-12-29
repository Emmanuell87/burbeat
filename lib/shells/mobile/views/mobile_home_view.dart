// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../app/navigation/app_navigator.dart';
import '../../../core/l10n/language.dart';
import '../../../core/models/playlist.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../features/library/state/library_model.dart';
import '../../../features/library/widgets/song_options.dart';
import '../../../features/library/widgets/song_tile.dart';
import '../../../features/metrics/widgets/played_shelf.dart';
import '../../../features/playlists/state/playlists_model.dart';
import '../../../features/playlists/widgets/playlist_cover.dart';
import '../../../features/playlists/widgets/playlists_view.dart';
import '../../../features/queue/state/queue_state.model.dart';

/// Home on the phone: a greeting with the Settings gear, the newest
/// playlists as a two-column grid of shortcuts, the songs played last and
/// most (rows of covers), and the songs added last (in two columns too in
/// landscape).
class MobileHomeView extends StatelessWidget {
  const MobileHomeView({super.key, required this.scrollKey});

  /// Keys the list, so each visit keeps its own scroll offset.
  final Key scrollKey;

  /// How many playlists and songs Home shows.
  static const playlistCount = 6;
  static const songCount = 30;

  static const double _inset = 16;

  /// "Good morning / afternoon / evening" for [now]'s local hour.
  static String greetingFor(DateTime now) => switch (now.hour) {
    >= 5 && < 12 => tr.goodMorning,
    >= 12 && < 18 => tr.goodAfternoon,
    _ => tr.goodEvening,
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final songs = context.watch<LibraryModel>().songs; // newest first
    final playlists = context.watch<PlaylistsModel>().playlists;
    final recent = songs.take(songCount).toList();
    final shortcuts =
        (List.of(playlists)..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
            .take(playlistCount)
            .toList();
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    // The screen's context (not the row's): the menu's dialogs outlive a row.
    Widget row(BuildContext _, int i) => SongTile(
      song: recent[i],
      artSize: 48,
      onLongPress: () => showSongSheet(
        context,
        recent[i],
        librarySongOptions(context, recent[i]),
      ),
      // Plays from the whole library, like the desktop Home.
      onTap: () => context.read<QueueStateModel>().setBaseQueue(
        songs,
        startAt: i,
        from: (kind: 'Library', name: 'Songs'),
      ),
    );

    return CustomScrollView(
      key: scrollKey,
      slivers: [
        SliverToBoxAdapter(
          child: _Header(colors: colors, top: landscape ? 4 : 20),
        ),
        if (shortcuts.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(_inset, landscape ? 4 : 16, _inset, 0),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                mainAxisExtent: _PlaylistShortcut.height,
              ),
              itemCount: shortcuts.length,
              itemBuilder: (_, i) =>
                  _PlaylistShortcut(playlist: shortcuts[i], index: i),
            ),
          ),
        // What was listened to here (nothing until there is).
        for (final list in PlayedList.values)
          SliverToBoxAdapter(
            child: PlayedShelf(
              list: list,
              padding: EdgeInsets.fromLTRB(
                _inset,
                landscape ? 12 : 28,
                _inset,
                0,
              ),
              cardSize: landscape ? 112 : 132,
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              _inset,
              landscape ? 12 : 28,
              _inset,
              landscape ? 4 : 8,
            ),
            child: Text(
              tr.recentlyAdded,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: AppTextSize.sectionHeading,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        if (recent.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(_inset),
              child: Text(
                tr.noSongsYetPhone,
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
          )
        else
          SliverPadding(
            // The rows keep their own 8 px inside.
            padding: EdgeInsets.fromLTRB(
              _inset - 8,
              0,
              _inset - 8,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            sliver: landscape
                ? SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 8,
                      // A row's height, more if the system's text is large.
                      mainAxisExtent: math.max(
                        72,
                        MediaQuery.textScalerOf(context).scale(48),
                      ),
                    ),
                    itemCount: recent.length,
                    itemBuilder: row,
                  )
                : SliverList.builder(
                    itemCount: recent.length,
                    itemBuilder: row,
                  ),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.colors, required this.top});

  final CustomColors colors;

  /// Space above it.
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, top, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              MobileHomeView.greetingFor(DateTime.now()),
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: AppTextSize.pageTitle,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            tooltip: tr.settings,
            onPressed: () =>
                context.read<AppNavigator>().goTo(AppRoute.settings),
            icon: Icon(
              LucideIcons.settings,
              size: AppIconSize.touch,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// A playlist shortcut: its cover and name on a dark tile; opens it.
class _PlaylistShortcut extends StatelessWidget {
  const _PlaylistShortcut({required this.playlist, required this.index});

  static const double height = 56;
  static const _tile = Color(0xFF1E1A22);

  final Playlist playlist;
  final int index;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return Material(
      color: _tile,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () => context.read<AppNavigator>().go(
          NavEntry(AppRoute.playlists, playlistId: playlist.id),
        ),
        child: Row(
          children: [
            SizedBox.square(
              dimension: height,
              child: PlaylistCover(
                art: playlist.coverImages,
                fallbackColor: playlistColor(playlist.id ?? index),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                playlist.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: AppTextSize.compactTitle,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

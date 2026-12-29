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
import '../../../core/ui/content_layout.dart';
import '../../../core/ui/options_sheet.dart';
import '../../../features/library/widgets/song_options.dart';
import '../../../features/library/widgets/song_tile.dart';
import '../../../features/player/widgets/artwork_tint.dart';
import '../../../features/playlists/state/playlists_model.dart';
import '../../../features/playlists/widgets/add_songs.dart';
import '../../../features/playlists/widgets/edit_playlist_details.dart';
import '../../../features/playlists/widgets/playlist_cover.dart';
import '../../../features/playlists/widgets/playlist_dialogs.dart';
import '../../../features/playlists/widgets/playlist_song_menu_button.dart';
import '../../../features/playlists/widgets/playlists_view.dart';
import '../../../features/queue/state/queue_state.model.dart';

/// The open playlist on the phone: back and ⋮ on top, a large cover over a
/// color taken from it, the name and "Playlist · 12 songs · 48 min", then
/// add songs, shuffle and play, and the songs (each with its ⋮ menu). In
/// landscape the cover goes beside the name and the buttons.
///
/// Once the name and the buttons scroll away, the bar on top shows the name
/// and a small play button.
class MobilePlaylistView extends StatefulWidget {
  const MobilePlaylistView({super.key, required this.scrollKey});

  /// Keys the list, so each visit keeps its own scroll offset.
  final Key scrollKey;

  static const double _cover = 196;
  static const double _coverLandscape = 116;
  static const _play = Color(0xFFCE93D8);
  static const _onPlay = Color(0xFF1B0B20);
  static const _meta = Color(0xFFB9B3BF);

  @override
  State<MobilePlaylistView> createState() => _MobilePlaylistViewState();
}

class _MobilePlaylistViewState extends State<MobilePlaylistView> {
  /// The cover, name and buttons: what has to scroll away for the bar to
  /// show the name.
  final _introKey = GlobalKey();

  /// Whether it has. Only the bar listens, so scrolling rebuilds nothing.
  final _collapsed = ValueNotifier(false);

  @override
  void dispose() {
    _collapsed.dispose();
    super.dispose();
  }

  /// Follows every scroll step, and the offset a visit comes back with (it
  /// arrives as a metrics change, not as a scroll).
  bool _onScroll(Notification n) {
    final metrics = switch (n) {
      ScrollUpdateNotification() => n.metrics,
      ScrollMetricsNotification() => n.metrics,
      _ => null,
    };
    if (metrics == null) return false;
    final intro = _introKey.currentContext?.size?.height;
    // Far enough down the intro isn't built anymore: it's off screen.
    _collapsed.value = intro == null
        ? metrics.pixels > 0
        : metrics.pixels >= intro;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final model = context.watch<PlaylistsModel>();
    final playlist = model.open!;
    final songs = model.openSongs;
    // Counts and covers come from the list (refreshed after changes); the
    // open one may be an older copy.
    final listed = model.playlists.firstWhere(
      (p) => p.id == playlist.id,
      orElse: () => playlist,
    );
    final queue = context.read<QueueStateModel>();
    final seconds = songs.fold<int>(0, (sum, s) => sum + s.duration);
    final meta = [
      tr.playlist,
      tr.songs(songs.length),
      if (seconds > 0) lengthLabel(seconds),
    ].join(' · ');
    // Dialogs need a context that outlives a list row's.
    final screenContext = context;
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    void playInOrder() {
      if (queue.shuffleEnabled) queue.setShuffle(false);
      queue.setBaseQueue(songs, from: (kind: 'Playlist', name: playlist.name));
    }

    final buttons = Padding(
      padding: landscape
          ? const EdgeInsets.only(right: 16)
          : const EdgeInsets.fromLTRB(8, 10, 16, 6),
      child: Row(
        children: [
          IconButton(
            tooltip: tr.addSongs,
            onPressed: () => showAddSongs(context, playlist.id!, playlist.name),
            icon: const Icon(
              LucideIcons.circlePlus,
              size: AppIconSize.large,
              color: MobilePlaylistView._meta,
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: tr.shuffle,
            onPressed: songs.isEmpty
                ? null
                : () => queue.playShuffled(
                    songs,
                    from: (kind: 'Playlist', name: playlist.name),
                  ),
            icon: const Icon(
              LucideIcons.shuffle,
              size: AppIconSize.large,
              color: MobilePlaylistView._play,
            ),
          ),
          const SizedBox(width: 14),
          _RoundPlay(
            size: 56,
            iconSize: AppIconSize.roundPlay,
            onTap: songs.isEmpty ? null : playInOrder,
          ),
        ],
      ),
    );

    return ArtworkTint(
      artPath: listed.coverImages.firstOrNull,
      fallback: Color.lerp(
        playlistColor(playlist.id ?? 0),
        colors.background,
        0.55,
      )!,
      tone: 22,
      builder: (tint) => LayoutBuilder(
        builder: (context, constraints) {
          const fade = 0.55;
          // The bar repeats the top of the page's gradient, so it isn't
          // seen until something passes under it.
          final underBar = Color.lerp(
            tint,
            colors.background,
            (_Bar.height / (constraints.maxHeight * fade)).clamp(0.0, 1.0),
          )!;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [tint, colors.background],
                stops: const [0.0, fade],
              ),
            ),
            child: NotificationListener<Notification>(
              onNotification: _onScroll,
              child: CustomScrollView(
                key: widget.scrollKey,
                slivers: [
                  PinnedHeaderSliver(
                    child: _Bar(
                      playlist: listed,
                      collapsed: _collapsed,
                      top: tint,
                      bottom: underBar,
                      onPlay: songs.isEmpty ? null : playInOrder,
                      colors: colors,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: KeyedSubtree(
                      key: _introKey,
                      child: landscape
                          ? _LandscapeIntro(
                              playlist: listed,
                              meta: meta,
                              buttons: buttons,
                              colors: colors,
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _Intro(
                                  playlist: listed,
                                  meta: meta,
                                  colors: colors,
                                ),
                                buttons,
                              ],
                            ),
                    ),
                  ),
                  if (songs.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          tr.noSongsInPlaylistPhone,
                          style: TextStyle(color: colors.textSecondary),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        8,
                        landscape ? 8 : 0,
                        0,
                        16 + MediaQuery.paddingOf(context).bottom,
                      ),
                      sliver: SliverList.builder(
                        itemCount: songs.length,
                        itemBuilder: (context, i) => SongTile(
                          song: songs[i],
                          artSize: 48,
                          onTap: () => queue.setBaseQueue(
                            songs,
                            startAt: i,
                            from: (kind: 'Playlist', name: playlist.name),
                          ),
                          onLongPress: () => showSongSheet(
                            screenContext,
                            songs[i],
                            playlistSongOptions(
                              screenContext,
                              songs[i],
                              playlist.id!,
                            ),
                          ),
                          trailing: PlaylistSongMenuButton(
                            song: songs[i],
                            playlistId: playlist.id!,
                            screenContext: screenContext,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The round play button, in the page and (smaller) in its bar.
class _RoundPlay extends StatelessWidget {
  const _RoundPlay({
    required this.size,
    required this.iconSize,
    required this.onTap,
  });

  final double size;
  final double iconSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MobilePlaylistView._play,
      shape: const CircleBorder(),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: size,
          child: Icon(
            Icons.play_arrow_rounded,
            size: iconSize,
            color: MobilePlaylistView._onPlay,
            semanticLabel: tr.play,
          ),
        ),
      ),
    );
  }
}

/// Stays on top: back and ⋮, with the name and a play button between them
/// once the page's own are out of sight ([collapsed]).
class _Bar extends StatelessWidget {
  const _Bar({
    required this.playlist,
    required this.collapsed,
    required this.top,
    required this.bottom,
    required this.onPlay,
    required this.colors,
  });

  static const double height = 56;

  final Playlist playlist;
  final ValueNotifier<bool> collapsed;

  /// The page's colors at the bar's edges.
  final Color top;
  final Color bottom;
  final VoidCallback? onPlay;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    final nav = context.read<AppNavigator>();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          height: height,
          child: Row(
            children: [
              const SizedBox(width: 4),
              IconButton(
                tooltip: tr.back,
                onPressed: nav.canGoBack ? nav.back : null,
                icon: Icon(
                  LucideIcons.arrowLeft,
                  size: AppIconSize.touch,
                  color: colors.textPrimary,
                ),
              ),
              Expanded(
                child: ValueListenableBuilder(
                  valueListenable: collapsed,
                  builder: (context, shown, child) => IgnorePointer(
                    ignoring: !shown,
                    child: ExcludeSemantics(
                      excluding: !shown,
                      child: AnimatedOpacity(
                        opacity: shown ? 1 : 0,
                        duration: const Duration(milliseconds: 150),
                        child: child,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          playlist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: AppTextSize.title,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _RoundPlay(
                        size: 40,
                        iconSize: AppIconSize.large,
                        onTap: onPlay,
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: tr.playlistOptions,
                icon: Icon(
                  LucideIcons.ellipsisVertical,
                  size: AppIconSize.touch,
                  color: colors.textPrimary,
                ),
                onPressed: () => showOptionsSheet(
                  context,
                  header: SheetTitleHeader(title: playlist.name),
                  options: [
                    SheetOption(
                      icon: LucideIcons.pencil,
                      label: tr.editDetails,
                      onTap: () => showEditPlaylistDetails(context, playlist),
                    ),
                    SheetOption(
                      icon: LucideIcons.trash,
                      label: tr.deletePlaylist,
                      danger: true,
                      onTap: () => deletePlaylistWithConfirm(context, playlist),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}

/// The cover with its shadow.
class _Cover extends StatelessWidget {
  const _Cover({required this.playlist, required this.size});

  final Playlist playlist;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => showEditPlaylistDetails(context, playlist),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x73000000),
              blurRadius: 32,
              offset: Offset(0, 12),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: PlaylistCover(
          art: playlist.coverImages,
          fallbackColor: playlistColor(playlist.id ?? 0),
        ),
      ),
    );
  }
}

/// The name, its description (if any) and "Playlist · 12 songs · 48 min".
/// Tapping the name or description edits them.
class _Name extends StatelessWidget {
  const _Name({
    required this.playlist,
    required this.meta,
    required this.colors,
    this.maxLines = 2,
  });

  final Playlist playlist;
  final String meta;
  final CustomColors colors;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final description = playlist.description;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () => showEditPlaylistDetails(context, playlist),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                playlist.name,
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: AppTextSize.coverTitle,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (description != null) ...[
                const SizedBox(height: 4),
                Text(
                  description,
                  maxLines: maxLines,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: AppTextSize.rowSubtitle,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          meta,
          style: const TextStyle(
            color: MobilePlaylistView._meta,
            fontSize: AppTextSize.meta,
          ),
        ),
      ],
    );
  }
}

/// The large cover, centered, and the name under it.
class _Intro extends StatelessWidget {
  const _Intro({
    required this.playlist,
    required this.meta,
    required this.colors,
  });

  final Playlist playlist;
  final String meta;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        Center(
          child: _Cover(playlist: playlist, size: MobilePlaylistView._cover),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
          child: _Name(playlist: playlist, meta: meta, colors: colors),
        ),
      ],
    );
  }
}

/// In landscape: the cover, and beside it the name and the [buttons].
class _LandscapeIntro extends StatelessWidget {
  const _LandscapeIntro({
    required this.playlist,
    required this.meta,
    required this.buttons,
    required this.colors,
  });

  final Playlist playlist;
  final String meta;
  final Widget buttons;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 16),
      child: Row(
        children: [
          _Cover(playlist: playlist, size: MobilePlaylistView._coverLandscape),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  // In line with the first button's icon.
                  padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
                  child: _Name(
                    playlist: playlist,
                    meta: meta,
                    colors: colors,
                    maxLines: 1,
                  ),
                ),
                const SizedBox(height: 4),
                buttons,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

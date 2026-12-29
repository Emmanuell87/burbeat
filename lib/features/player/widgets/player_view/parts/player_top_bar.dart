// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import 'package:burbeat/core/models/playlist.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/state/artwork_panel.model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/core/platform/app_window.dart';
import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/ui/menu_tile.dart';
import 'package:burbeat/core/theme/icon_sizes.dart';
import '../../../../../core/l10n/language.dart';
import '../../lyrics_translate_button.dart';

/// Song actions the player menu delegates to the screen that owns the
/// dialogs (library/playlists state lives there).
class PlayerMenuActions {
  const PlayerMenuActions({
    required this.addToQueue,
    required this.addToPlaylist,
    required this.removeFromPlaylist,
    required this.editMetadata,
    required this.addToLibrary,
    required this.download,
  });

  final void Function(Song song) addToQueue;
  final void Function(Song song) addToPlaylist;

  /// [playlists]: the ones that contain [song] (never empty).
  final void Function(Song song, List<Playlist> playlists) removeFromPlaylist;
  final void Function(Song song) editMetadata;

  /// Keeps a song heard by streaming in the library, without downloading it.
  final void Function(Song song) addToLibrary;

  /// Downloads a song heard by streaming.
  final void Function(Song song) download;
}

/// Top-right controls of the expanded player: "Show artwork" (lyrics view
/// only), fullscreen toggle and the song menu.
class PlayerTopBar extends StatelessWidget {
  const PlayerTopBar({
    super.key,
    required this.fg,
    required this.accent,
    required this.actions,
  });

  /// Foreground color matching the pane's background.
  final Color fg;

  /// Artwork accent (same as the active lyric line).
  final Color accent;
  final PlayerMenuActions actions;

  @override
  Widget build(BuildContext context) {
    final panel = context.watch<ArtworkPanelModel>();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (panel.showLyrics) ...[
          LyricsTranslateButton(color: fg, activeColor: accent),
          IconButton(
            tooltip: tr.showArtwork,
            // Material on purpose: the user wants it filled (Lucide is
            // outline-only), in the artwork's accent like the active lyric.
            icon: const Icon(Icons.album, size: AppIconSize.large),
            color: accent,
            onPressed: () {
              // Now a normal open player: the lyrics button toggles views
              // again instead of closing the player.
              panel.setOpenedByLyrics(false);
              panel.setLyrics(false);
            },
          ),
        ],
        if (AppWindow.isSupported)
          ValueListenableBuilder<bool>(
            valueListenable: AppWindow.instance.isFullScreen,
            builder: (_, full, _) => IconButton(
              tooltip: full ? tr.exitFullScreen : tr.fullScreen,
              icon: Icon(
                full ? LucideIcons.minimize : LucideIcons.maximize,
                size: AppIconSize.large,
              ),
              color: fg,
              onPressed: AppWindow.instance.toggleFullScreen,
            ),
          ),
        _SongMenuButton(fg: fg, actions: actions),
      ],
    );
  }
}

enum _MenuAction {
  addToQueue,
  addToPlaylist,
  removeFromPlaylist,
  edit,
  addToLibrary,
  download,
}

class _SongMenuButton extends StatefulWidget {
  const _SongMenuButton({required this.fg, required this.actions});

  final Color fg;
  final PlayerMenuActions actions;

  @override
  State<_SongMenuButton> createState() => _SongMenuButtonState();
}

class _SongMenuButtonState extends State<_SongMenuButton> {
  final _buttonKey = GlobalKey();

  /// The song being played, with its DB id (needed for playlists); a
  /// song heard by streaming has none until it's downloaded.
  Future<Song?> _currentSong() async {
    final current = context.read<QueueStateModel>().current;
    if (current != null && current.id != null) return current;
    final id = current?.youtubeId ?? context.read<PlayerStateModel>().id;
    if (id == null) return null;
    return await DatabaseService().getByYoutubeId(id) ?? current;
  }

  Future<void> _open() async {
    final song = await _currentSong();
    if (song == null || !mounted) return;
    // Known before showing the menu, so "Remove from playlist" only appears
    // when there is something to remove.
    final inPlaylists = song.id == null
        ? const <Playlist>[]
        : await DatabaseService().getPlaylistsContainingSong(song.id!);
    if (!mounted) return;

    final box = _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final position = RelativeRect.fromRect(
      box.localToGlobal(Offset.zero, ancestor: overlay) & box.size,
      Offset.zero & overlay.size,
    );

    final choice = await showMenu<_MenuAction>(
      context: context,
      position: position,
      items: [
        _item(_MenuAction.addToQueue, LucideIcons.listEnd, tr.addToQueue),
        _item(
          _MenuAction.addToPlaylist,
          LucideIcons.squarePlus,
          tr.addToPlaylist,
        ),
        if (inPlaylists.isNotEmpty)
          _item(
            _MenuAction.removeFromPlaylist,
            LucideIcons.squareMinus,
            tr.removeFromPlaylist,
          ),
        // Downloads keep the API's title and artist; only local imports
        // can be edited.
        if (song.isLocalImport)
          _item(_MenuAction.edit, LucideIcons.pencil, tr.editMetadata),
        if (song.id == null)
          _item(
            _MenuAction.addToLibrary,
            LucideIcons.heartPlus,
            tr.addToLibrary,
          ),
        // Also in the library without its file.
        if (song.isStream)
          _item(_MenuAction.download, LucideIcons.download, tr.download),
      ],
    );
    if (!mounted || choice == null) return;

    final a = widget.actions;
    switch (choice) {
      case _MenuAction.addToQueue:
        a.addToQueue(song);
      case _MenuAction.addToPlaylist:
        a.addToPlaylist(song);
      case _MenuAction.removeFromPlaylist:
        a.removeFromPlaylist(song, inPlaylists);
      case _MenuAction.edit:
        a.editMetadata(song);
      case _MenuAction.addToLibrary:
        a.addToLibrary(song);
      case _MenuAction.download:
        a.download(song);
    }
  }

  PopupMenuItem<_MenuAction> _item(
    _MenuAction value,
    IconData icon,
    String label,
  ) => MenuTile(
    value: value,
    child: Row(
      children: [
        Icon(icon, size: AppIconSize.action),
        const SizedBox(width: 12),
        Text(label),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: _buttonKey,
      tooltip: tr.moreOptions,
      icon: const Icon(LucideIcons.ellipsis, size: AppIconSize.large),
      color: widget.fg,
      onPressed: _open,
    );
  }
}

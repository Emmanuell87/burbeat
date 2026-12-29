// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../app/navigation/app_navigator.dart';
import '../../../core/l10n/language.dart';
import '../../../core/models/playlist.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/models/song.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/utils/logging.dart';
import '../../library/widgets/song_actions.dart';
import '../../streaming/stream_actions.dart';
import '../state/playlists_model.dart';

/// Asks for a new playlist's name; null if cancelled.
Future<String?> showCreatePlaylistDialog(BuildContext context) async {
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      // With the keyboard up in landscape there's little height: it scrolls,
      // and its margins (24 by default) leave room for the field.
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 8),
      title: Text(tr.newPlaylist),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: tr.playlistName,
          border: OutlineInputBorder(),
        ),
        onSubmitted: (v) {
          if (v.trim().isNotEmpty) Navigator.pop(ctx, v.trim());
        },
      ),
      actions: [
        TextButton(child: Text(tr.cancel), onPressed: () => Navigator.pop(ctx)),
        FilledButton(
          child: Text(tr.create),
          onPressed: () {
            final name = controller.text.trim();
            if (name.isNotEmpty) Navigator.pop(ctx, name);
          },
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

/// Lets the user add [song] to one of their playlists, or to a new one.
/// A song heard by streaming is kept in the library then, without
/// downloading it (playlists only hold library songs).
///
/// [context] must outlive the dialog (the screen's, not a list row's).
Future<void> showAddToPlaylistDialog(BuildContext context, Song song) async {
  final playlists = context.read<PlaylistsModel>();
  Future<void> addTo(Playlist pl) async {
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      final kept = await songInLibrary(context, song);
      await playlists.addSong(pl.id!, kept!.id!);
      message = tr.addedToPlaylist(pl.name);
    } catch (e) {
      logW('[Playlists] adding ${song.youtubeId}: $e');
      message = tr.couldntAdd(song.title);
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr.addToPlaylist),
      content: SizedBox(
        width: 300,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ...playlists.playlists.map(
                (pl) => ListTile(
                  leading: const Icon(
                    LucideIcons.squareLibrary,
                    size: AppIconSize.action,
                  ),
                  title: Text(pl.name),
                  onTap: () {
                    Navigator.pop(ctx);
                    if (context.mounted) addTo(pl);
                  },
                ),
              ),
              if (playlists.playlists.isNotEmpty) const Divider(),
              ListTile(
                leading: const Icon(LucideIcons.plus, size: AppIconSize.action),
                title: Text(tr.newPlaylistEllipsis),
                onTap: () async {
                  Navigator.pop(ctx);
                  // Wait for the pop animation to settle before opening
                  // a second dialog — avoids _dependents.isEmpty assertion.
                  await WidgetsBinding.instance.endOfFrame;
                  if (!context.mounted) return;
                  final name = await showCreatePlaylistDialog(context);
                  if (name == null || !context.mounted) return;
                  final pl = await playlists.create(name);
                  if (context.mounted) await addTo(pl);
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Lets the user pick which of [playlists] (the ones containing [song])
/// to remove it from.
///
/// [context] must outlive the dialog (the screen's, not a list row's).
Future<void> showRemoveFromPlaylistDialog(
  BuildContext context,
  Song song,
  List<Playlist> playlists,
) async {
  if (song.id == null || playlists.isEmpty) return;
  final model = context.read<PlaylistsModel>();
  final pl = await showDialog<Playlist>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(tr.removeFromPlaylist),
      children: [
        for (final p in playlists)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, p),
            child: Row(
              children: [
                const Icon(LucideIcons.squareMinus, size: AppIconSize.action),
                const SizedBox(width: 12),
                Expanded(child: Text(p.name)),
              ],
            ),
          ),
      ],
    ),
  );
  if (pl == null || !context.mounted) return;
  await model.removeSong(pl.id!, song.id!);
  if (!context.mounted) return;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(tr.removedFromPlaylist(pl.name))));
}

/// Asks to confirm, then deletes [playlist] and drops it from the
/// navigation history (going back past it skips it). The songs only it has
/// can go with it, if the user ticks so: they'd stay in the library
/// otherwise, to be deleted one by one.
Future<void> deletePlaylistWithConfirm(
  BuildContext context,
  Playlist playlist,
) async {
  final playlists = context.read<PlaylistsModel>();
  final nav = context.read<AppNavigator>();
  final deleteSongs = songsDeleter(context);
  final shared = librarySharedHere(context);
  final own = await playlists.songsOnlyIn(playlist.id!);
  if (!context.mounted) return;
  final withSongs = await showDialog<bool>(
    context: context,
    builder: (_) => DeletePlaylistDialog(
      name: playlist.name,
      ownSongs: own.length,
      otherSongs: (playlist.songCount ?? own.length) - own.length,
      shared: shared,
    ),
  );
  if (withSongs == null) return;
  await playlists.delete(playlist.id!);
  nav.forgetPlaylist(playlist.id!);
  if (withSongs) await deleteSongs(own);
}

/// Asks before deleting a playlist. Pops whether its songs go too; null if
/// cancelled.
class DeletePlaylistDialog extends StatefulWidget {
  const DeletePlaylistDialog({
    super.key,
    required this.name,
    required this.ownSongs,
    required this.otherSongs,
    required this.shared,
  });

  final String name;

  /// Its songs in no other playlist (the ones that can go with it), and the
  /// rest (they stay).
  final int ownSongs;
  final int otherSongs;

  /// Whether the library is shared with other devices.
  final bool shared;

  @override
  State<DeletePlaylistDialog> createState() => _DeletePlaylistDialogState();
}

class _DeletePlaylistDialogState extends State<DeletePlaylistDialog> {
  bool _withSongs = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final n = widget.ownSongs, others = widget.otherSongs;
    final notes = [
      if (_withSongs)
        widget.shared ? tr.songsLeaveEverywhere : tr.filesDeletedHere,
      if (others > 0) tr.othersStay(others),
    ];
    return AlertDialog(
      scrollable: true,
      title: Text(tr.deletePlaylistQuestion),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr.deleteNamed(widget.name)),
          if (n > 0) ...[
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _withSongs,
              onChanged: (v) => setState(() => _withSongs = v ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(tr.alsoDeleteSongs(n)),
              subtitle: notes.isEmpty ? null : Text(notes.join(' ')),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          child: Text(tr.cancel),
          onPressed: () => Navigator.pop(context),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: colors.danger),
          onPressed: () => Navigator.pop(context, _withSongs),
          child: Text(tr.delete),
        ),
      ],
    );
  }
}

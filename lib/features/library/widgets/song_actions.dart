// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/ui/message_bar.dart';
import '../../downloads/state/downloads_upgrade.dart';
import '../../downloads/state/song_downloads.dart';
import '../../sync/state/library_sync.dart';
import '../../player/state/player_state.model.dart';
import '../../playlists/state/playlists_model.dart';
import '../../queue/state/queue_state.model.dart';
import '../state/library_model.dart';

/// Asks for a song's title and artist (importing a file, or editing a
/// song). Null if cancelled; the title is never empty.
Future<({String title, String author})?> showSongMetaDialog(
  BuildContext context, {
  required String suggestedTitle,
  String initialAuthor = '',
  bool importing = true,
}) => showDialog<({String title, String author})?>(
  context: context,
  builder: (ctx) => _SongMetaDialog(
    suggestedTitle: suggestedTitle,
    initialAuthor: initialAuthor,
    importing: importing,
  ),
);

/// "Update to Normal" for a download not in the quality Settings chooses
/// for downloads; null for the rest (nothing to update).
String? updateDownloadLabel(BuildContext context, Song song) {
  final upgrade = context.read<DownloadsUpgrade?>();
  if (upgrade == null || !upgrade.canUpdate(song)) return null;
  return tr.updateTo(DownloadsUpgrade.labelOf(upgrade.quality));
}

/// Saves [song] again in the download quality chosen, saying how it went.
///
/// [context] must outlive the download (the screen's, not a list row's).
Future<void> updateSongDownload(BuildContext context, Song song) async {
  final messenger = ScaffoldMessenger.of(context);
  final upgrade = context.read<DownloadsUpgrade>();
  final label = DownloadsUpgrade.labelOf(upgrade.quality);
  messenger.showSnackBar(
    SnackBar(content: Text(tr.updatingTo(song.title, label))),
  );
  final message = await upgrade.updateOne(song);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(messageBar(message));
}

/// What the shared library adds to a song's menu.
enum SharedSongAction {
  /// A song of the library that isn't on this device: get its file here.
  download('download'),

  /// Delete its file here; it stays in the library, playing from the PC.
  removeDownload('removeDownload');

  const SharedSongAction(this.value);

  String get label => switch (this) {
    download => tr.download,
    removeDownload => tr.removeDownload,
  };

  /// Its menu value (desktop).
  final String value;
}

/// Whether the library is shared (this device syncs with the PC).
bool librarySharedHere(BuildContext context) =>
    context.read<LibrarySync?>()?.isOn ?? false;

/// What can be done with the file of [song], in the library: get it here if
/// it isn't, or, sharing the library, leave only the song.
List<SharedSongAction> sharedSongActions(BuildContext context, Song song) {
  if (song.id == null || song.isLocalImport) return const [];
  if (song.isStream) return const [SharedSongAction.download];
  return [if (librarySharedHere(context)) SharedSongAction.removeDownload];
}

Future<void> runSharedSongAction(
  BuildContext context,
  SharedSongAction action,
  Song song,
) => switch (action) {
  SharedSongAction.download => downloadSongHere(context, song),
  SharedSongAction.removeDownload => removeSongDownload(context, song),
};

/// Gets the file of [song] (in the library, not on this device): from the
/// PC when it has it, else from YouTube.
///
/// [context] must outlive the download (the screen's, not a list row's).
Future<void> downloadSongHere(BuildContext context, Song song) async {
  final messenger = ScaffoldMessenger.of(context);
  final downloads = context.read<SongDownloads>();
  if (downloads.allowed) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(messageBar(tr.downloadingSong(song.title)));
  }
  final message = await downloads.download(
    SongDownloads.linkFor(song.youtubeId),
    title: song.title,
    author: song.author,
    artUrl: song.thumbnailUrl,
  );
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(messageBar(message));
}

/// Deletes [song]'s file here; it stays in the library everywhere.
Future<void> removeSongDownload(BuildContext context, Song song) async {
  final player = context.read<PlayerStateModel>();
  final sync = context.read<LibrarySync>();
  final messenger = ScaffoldMessenger.of(context);
  if (player.currentFile == song.filePath) {
    messenger.showSnackBar(SnackBar(content: Text(tr.playingRemoveLater)));
    return;
  }
  await sync.removeDownload(song);
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        sync.isOnPc(song.youtubeId) || sync.role == SyncRole.pc
            ? tr.removedStaysInLibrary
            : tr.removedStreams,
      ),
    ),
  );
}

/// The label of deleting [song]: with a shared library it leaves every
/// device, and one not downloaded has no file to delete.
String deleteSongLabel(BuildContext context, Song song, {String? plain}) =>
    librarySharedHere(context) || song.isStream
    ? tr.removeFromLibrary
    : plain ?? tr.delete;

/// Asks for confirmation, then deletes [song] from disk and the library
/// (stopping it first if it's the one playing).
///
/// [context] must outlive the dialog (the screen's, not a list row's).
Future<void> deleteSongWithConfirm(BuildContext context, Song song) async {
  final colors = Theme.of(context).extension<CustomColors>()!;
  final delete = songsDeleter(context);

  final shared = librarySharedHere(context);
  final confirm = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(
        shared || song.isStream
            ? tr.removeFromLibraryQuestion
            : tr.deleteSongQuestion,
      ),
      content: Text(
        shared
            ? tr.deleteSharedSong(song.title)
            : song.isStream
            ? tr.deleteStreamedSong(song.title)
            : tr.deleteLocalSong(song.title),
      ),
      actions: [
        TextButton(
          child: Text(tr.cancel),
          onPressed: () => Navigator.pop(context, false),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: colors.danger),
          onPressed: () => Navigator.pop(context, true),
          child: Text(shared || song.isStream ? tr.remove : tr.delete),
        ),
      ],
    ),
  );

  if (confirm == true) await delete([song]);
}

/// Deletes songs from disk and the library, without asking (stopping the
/// one playing first). Got before a dialog or a screen that may be gone by
/// the time it's called.
Future<void> Function(List<Song> songs) songsDeleter(BuildContext context) {
  final player = context.read<PlayerStateModel>();
  final library = context.read<LibraryModel>();
  final playlists = context.read<PlaylistsModel>();
  final queue = context.read<QueueStateModel>();
  return (songs) async {
    if (songs.isEmpty) return;
    // Off the queue first (if one was playing, the player moves on): the
    // files must not be open when they're deleted.
    queue.removeSongs(songs);
    if (songs.any((s) => s.filePath == player.currentFile)) {
      try {
        await player.player.stop();
      } catch (_) {}
    }

    for (final song in songs) {
      await library.deleteFromDisk(song);
    }
    // They left every playlist (FK cascade): refresh counts and covers.
    playlists.load();

    // Defer the list changes to avoid mouse_tracker assertion on desktop.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        library.removeAll(songs);
        songs.forEach(playlists.dropSong);
      })
      ..ensureVisualUpdate();
  };
}

/// Lets the user change [song]'s title and artist, everywhere it shows.
/// Only for local imports: downloads keep what the API gave them.
///
/// [context] must outlive the dialog (the screen's, not a list row's).
Future<void> editSongMeta(BuildContext context, Song song) async {
  if (!song.isLocalImport) return;
  final messenger = ScaffoldMessenger.of(context);
  final result = await showSongMetaDialog(
    context,
    suggestedTitle: song.title,
    initialAuthor: song.author == 'Unknown' ? '' : song.author,
    importing: false,
  );
  if (result == null || !context.mounted) return;
  final title = result.title;
  final author = result.author.isEmpty ? 'Unknown' : result.author;
  await context.read<LibraryModel>().updateMeta(
    song.youtubeId,
    title: title,
    author: author,
  );
  if (!context.mounted) return;
  context.read<PlayerStateModel>().updateMetadata(
    song.youtubeId,
    title: title,
    author: author,
  );
  context.read<PlaylistsModel>().updateSongMeta(
    song.youtubeId,
    title: title,
    author: author,
  );
  messenger.showSnackBar(SnackBar(content: Text(tr.metadataUpdated)));
}

class _SongMetaDialog extends StatefulWidget {
  final String suggestedTitle;
  final String initialAuthor;

  /// Importing a file, not editing a song.
  final bool importing;

  const _SongMetaDialog({
    required this.suggestedTitle,
    this.initialAuthor = '',
    this.importing = true,
  });

  @override
  State<_SongMetaDialog> createState() => _SongMetaDialogState();
}

class _SongMetaDialogState extends State<_SongMetaDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _authorCtrl;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.suggestedTitle);
    _authorCtrl = TextEditingController(text: widget.initialAuthor);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _authorCtrl.dispose();
    super.dispose();
  }

  void _confirm() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    Navigator.pop(context, (title: title, author: _authorCtrl.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // With the keyboard up in landscape there's little height: it scrolls,
      // and its margins (24 by default) leave room for the field.
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 8),
      title: Text(widget.importing ? tr.importFile : tr.editMetadata),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _titleCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: tr.title,
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => FocusScope.of(context).nextFocus(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _authorCtrl,
              decoration: InputDecoration(
                labelText: tr.artist,
                hintText: tr.unknown,
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _confirm(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          child: Text(tr.cancel),
          onPressed: () => Navigator.pop(context),
        ),
        FilledButton(
          onPressed: _confirm,
          child: Text(widget.importing ? tr.importVerb : tr.save),
        ),
      ],
    );
  }
}

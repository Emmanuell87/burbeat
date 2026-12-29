// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/ui/options_sheet.dart';
import '../../playlists/widgets/playlist_dialogs.dart';
import '../../queue/widgets/song_queue_menu.dart';
import '../../streaming/stream_actions.dart';
import 'song_actions.dart';
import 'song_tile.dart';

/// A song's menu on the phone (its ⋮, or a long press on its row): a sheet
/// with the song on top and [options] under it.
///
/// [context] runs the options' dialogs, so it must outlive a list row (the
/// screen's).
Future<void> showSongSheet(
  BuildContext context,
  Song song,
  List<SheetOption> options,
) => showOptionsSheet(
  context,
  header: SongSheetHeader(song: song),
  options: options,
);

/// "Play next" and "Add to queue".
List<SheetOption> songQueueOptions(BuildContext context, Song song) => [
  SheetOption(
    icon: LucideIcons.listStart,
    label: tr.playNext,
    onTap: () => handleQueueMenu(context, 'next', song),
  ),
  SheetOption(
    icon: LucideIcons.listEnd,
    label: tr.addToQueue,
    onTap: () => handleQueueMenu(context, 'queue', song),
  ),
];

SheetOption addToPlaylistOption(BuildContext context, Song song) => SheetOption(
  icon: LucideIcons.squarePlus,
  label: tr.addToPlaylist,
  onTap: () => showAddToPlaylistDialog(context, song),
);

/// "Update to Normal" when [song] isn't in the download quality chosen.
List<SheetOption> updateDownloadOptions(BuildContext context, Song song) => [
  if (updateDownloadLabel(context, song) case final label?)
    SheetOption(
      icon: LucideIcons.refreshCw,
      label: label,
      onTap: () => updateSongDownload(context, song),
    ),
];

/// A library song's options (also the player's): queue, playlist, update
/// its download's quality, edit (local imports only), delete.
List<SheetOption> librarySongOptions(BuildContext context, Song song) => [
  ...songQueueOptions(context, song),
  addToPlaylistOption(context, song),
  ...updateDownloadOptions(context, song),
  for (final a in sharedSongActions(context, song))
    SheetOption(
      icon: a == SharedSongAction.download
          ? LucideIcons.download
          : LucideIcons.circleMinus,
      label: a.label,
      onTap: () => runSharedSongAction(context, a, song),
    ),
  if (song.isLocalImport)
    SheetOption(
      icon: LucideIcons.pencil,
      label: tr.editMetadata,
      onTap: () => editSongMeta(context, song),
    ),
  SheetOption(
    icon: LucideIcons.trash,
    label: deleteSongLabel(context, song, plain: tr.deleteFromDevice),
    danger: true,
    onTap: () => deleteSongWithConfirm(context, song),
  ),
];

/// "Add to library" for a song heard by streaming that isn't there.
List<SheetOption> addToLibraryOptions(BuildContext context, Song song) => [
  if (canAddToLibrary(context, song))
    SheetOption(
      icon: LucideIcons.heartPlus,
      label: tr.addToLibrary,
      onTap: () => addToLibrary(context, song),
    ),
];

/// A song heard by streaming (the player's, the queue's): queue, keep it in
/// the library, download, playlist (keeps it too).
List<SheetOption> streamedSongOptions(BuildContext context, Song song) => [
  ...songQueueOptions(context, song),
  ...addToLibraryOptions(context, song),
  if (canDownloadStreamed(context, song))
    SheetOption(
      icon: LucideIcons.download,
      label: tr.download,
      onTap: () => downloadStreamedSong(context, song),
    ),
  addToPlaylistOption(context, song),
];

/// The song atop its sheet: artwork, title and artist.
class SongSheetHeader extends StatelessWidget {
  const SongSheetHeader({super.key, required this.song});

  final Song song;

  static const double _art = 52;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox.square(dimension: _art, child: _artwork()),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SheetTitleHeader(title: song.title, subtitle: song.author),
        ),
      ],
    );
  }

  /// A downloaded file, or (queue rows) a URL; the placeholder without one.
  Widget _artwork() {
    final art = song.thumbnailUrl;
    if (art == null || art.isEmpty) return const SongArtPlaceholder();
    Widget fallback(_, _, _) => const SongArtPlaceholder();
    return art.startsWith('http')
        ? Image.network(art, fit: BoxFit.cover, errorBuilder: fallback)
        : Image.file(File(art), fit: BoxFit.cover, errorBuilder: fallback);
  }
}

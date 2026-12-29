// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import '../../../core/database/database.service.dart';
import '../../../core/l10n/language.dart';
import '../../../core/utils/logging.dart';
import '../../library/state/library_model.dart';
import '../../playlists/state/playlists_model.dart';
import '../../search/models/search_result.dart';
import 'song_downloads.dart';

/// "Download all" on a pasted album or playlist: a playlist of the same
/// name (the one already there if it has that name) gets its songs in
/// their order: the ones in the library at once, the rest as each
/// download finishes. The downloads go through the usual queue, one at a
/// time, shown (and cancelled) in the downloads list.
class CollectionDownloads {
  CollectionDownloads({
    required SongDownloads downloads,
    required LibraryModel library,
    required PlaylistsModel playlists,
    DatabaseService? db,
  }) : _downloads = downloads,
       _library = library,
       _playlists = playlists,
       _db = db ?? DatabaseService();

  final SongDownloads _downloads;
  final LibraryModel _library;
  final PlaylistsModel _playlists;
  final DatabaseService _db;

  /// How many of [c]'s songs aren't in the library yet.
  int missing(LinkCollection c) =>
      c.songs.where((s) => !_library.has(s.youtubeId)).length;

  /// Starts it; the message to show. [done] completes when every download
  /// ended (tests).
  Future<String> downloadAll(LinkCollection c, {Completer<void>? done}) async {
    if (missing(c) > 0 && !_downloads.allowed) {
      return SongDownloads.mobileDataOffMessage;
    }
    final order = [for (final s in c.songs) s.youtubeId];
    final name = c.title.trim().isEmpty ? c.kindShown : c.title.trim();
    final existing = _playlists.playlists.where((p) => p.name == name);
    final playlistId =
        existing.firstOrNull?.id ?? (await _playlists.create(name)).id!;

    Future<void> place(String id) async {
      try {
        await _db.placeInPlaylist(playlistId, id, order: order);
      } catch (e) {
        logW('[Collection] $id not placed: $e');
      }
    }

    final waiting = <Future<void>>[];
    for (final s in c.songs) {
      if (_library.has(s.youtubeId)) {
        await place(s.youtubeId);
        continue;
      }
      final queued = _downloads.download(
        SongDownloads.linkFor(s.youtubeId),
        title: s.title,
        author: s.author,
        artUrl: s.thumbnailUrl,
      );
      waiting.add(
        queued.then((_) async {
          if (await _db.existsByYoutubeId(s.youtubeId)) {
            await place(s.youtubeId);
            await _playlists.refresh();
          }
        }),
      );
    }
    await _playlists.refresh();
    unawaited(
      Future.wait(waiting).whenComplete(() {
        if (done != null && !done.isCompleted) done.complete();
      }),
    );
    final count = waiting.length;
    if (count == 0) return tr.allInLibrary(name);
    return tr.downloadingInto(count, name);
  }
}

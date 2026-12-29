// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/language.dart';
import '../../core/models/song.dart';
import '../../core/ui/message_bar.dart';
import '../../core/utils/logging.dart';
import '../downloads/state/song_downloads.dart';
import '../library/state/library_model.dart';
import '../playlists/state/playlists_model.dart';
import '../queue/state/queue_state.model.dart';
import '../search/models/search_result.dart';
import '../settings/state/playback_settings.dart';
import 'stream_songs.dart';

/// What a song that can't stream says (on mobile data, with streaming off
/// there in Settings).
String get streamOffMessage => tr.mobileStreamingOff;

/// Whether a search result can play now: downloaded, or streaming is
/// allowed on this network. Tells the user why not.
bool _canPlay(BuildContext context, String youtubeId) {
  final prefs = context.read<PlaybackSettings?>();
  if (prefs == null || prefs.canStream) return true;
  if (context.read<LibraryModel>().has(youtubeId)) return true;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(streamOffMessage)));
  return false;
}

/// Plays a search result right away (by streaming, or its file if it's
/// already downloaded), and a moment later its radio follows it: songs
/// like it, as YouTube Music lines them up. "Playing from Radio" over its
/// title. With the radio off in Settings it plays alone ("Playing from
/// Search").
///
/// [context] must outlive the cover's fetch (a screen's, not a list row's).
Future<void> playSearchResult(BuildContext context, SearchResult result) async {
  if (!_canPlay(context, result.youtubeId)) return;
  final queue = context.read<QueueStateModel>();
  final streams = context.read<StreamSongs>();
  final radioOn = context.read<PlaybackSettings?>()?.radioAfterSearch ?? true;
  final song = await streams.songFor(result);
  final from = (kind: radioOn ? 'Radio' : 'Search', name: song.title);
  final turn = ++_radioTurn;
  queue.setBaseQueue([song], from: from);
  if (!radioOn) return;
  final radio = await streams.radioFor(song.youtubeId);
  // Another song was picked from a search meanwhile: its radio goes.
  if (turn != _radioTurn) return;
  queue.appendToBase(radio, from: from);
}

/// Plays a pasted album or playlist from its song at [start] (streamed, or
/// the library's file), the rest of it after ("Playing from Album" over its
/// name). The first plays at once; the others follow as their covers are
/// saved, a few at a time.
Future<void> playCollection(
  BuildContext context,
  LinkCollection collection, {
  int start = 0,
}) async {
  final songs = collection.songs;
  if (start < 0 || start >= songs.length) return;
  if (!_canPlay(context, songs[start].youtubeId)) return;
  final queue = context.read<QueueStateModel>();
  final streams = context.read<StreamSongs>();
  final from = (kind: collection.kind, name: collection.title);
  final turn = ++_radioTurn;
  if (queue.remote != null) {
    // Playing on another device: it gets the whole list at once.
    final all = await Future.wait([
      for (final r in songs) streams.songFor(r, later: true),
    ]);
    if (turn == _radioTurn) queue.setBaseQueue(all, startAt: start, from: from);
    return;
  }
  queue.setBaseQueue([await streams.songFor(songs[start])], from: from);
  final rest = songs.sublist(start + 1);
  for (var i = 0; i < rest.length; i += 6) {
    final batch = await Future.wait([
      for (final r in rest.skip(i).take(6)) streams.songFor(r, later: true),
    ]);
    // Something else was picked meanwhile.
    if (turn != _radioTurn || !queue.appendToBase(batch, from: from)) return;
  }
}

/// Counts the songs played from a search: only the last one's radio fills
/// the queue.
var _radioTurn = 0;

/// "Play next" / "Add to queue" for a search result ([next]: play next).
Future<void> queueSearchResult(
  BuildContext context,
  SearchResult result, {
  required bool next,
}) async {
  if (!_canPlay(context, result.youtubeId)) return;
  final queue = context.read<QueueStateModel>();
  final messenger = ScaffoldMessenger.of(context);
  final song = await context.read<StreamSongs>().songFor(result);
  if (next) {
    queue.playNext(song);
  } else {
    queue.addToQueue(song);
  }
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        next ? tr.willPlayNext(song.title) : tr.addedToQueue(song.title),
      ),
    ),
  );
}

/// The library's copy of [song]: one heard by streaming is kept there first,
/// without downloading it (a playlist only holds library songs). One that's
/// downloading now is waited for: it comes with its own.
///
/// [context] must outlive the wait (a screen's, not a list row's).
Future<Song?> songInLibrary(BuildContext context, Song song) async {
  if (song.id != null) return song;
  final id = song.youtubeId;
  final library = context.read<LibraryModel>();
  final have = library.find(id);
  if (have != null) return have;
  final streams = context.read<StreamSongs>();
  final downloads = context.read<SongDownloads>();
  final playlists = context.read<PlaylistsModel>();
  if (downloads.statusOf(id) != null) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(tr.downloadingFirst(song.title))));
    await downloads.download(SongDownloads.linkFor(id));
    final got = library.find(id);
    if (got != null) return got;
  }
  await library.addStreamed(song);
  unawaited(
    library
        .coverLater(id, streams.keptCoverFor)
        .then((_) => playlists.refresh()) // the one open shows it too
        .catchError((Object e) => logW('[Library] the cover of $id: $e')),
  );
  return library.find(id);
}

/// Whether [song] is heard by streaming and can be downloaded now: not
/// downloaded yet (it may be in the library without its file), nor
/// downloading.
bool canDownloadStreamed(BuildContext context, Song song) =>
    song.isStream &&
    (context.read<LibraryModel>().find(song.youtubeId)?.isStream ?? true) &&
    context.read<SongDownloads>().statusOf(song.youtubeId) == null;

/// Whether [song] can be kept in the library without downloading it: not
/// there yet, nor on its way.
bool canAddToLibrary(BuildContext context, Song song) =>
    song.isStream &&
    !context.read<LibraryModel>().has(song.youtubeId) &&
    context.read<SongDownloads>().statusOf(song.youtubeId) == null;

/// A search result as a song to keep or download: with its web cover.
Song songOfResult(SearchResult result) => Song.stream(
  youtubeId: result.youtubeId,
  title: result.title,
  author: result.author,
  thumbnailUrl: result.thumbnailUrl,
  duration: result.duration,
);

/// Keeps a song heard by streaming in the library without downloading it.
/// [quietly]: without a message (where none would be seen).
Future<void> addToLibrary(
  BuildContext context,
  Song song, {
  bool quietly = false,
}) async {
  final streams = context.read<StreamSongs>();
  final library = context.read<LibraryModel>();
  final messenger = quietly ? null : ScaffoldMessenger.of(context);
  // The cover comes later: said now, it's already there.
  messenger?.showSnackBar(
    SnackBar(content: Text(tr.addedToLibrary(song.title))),
  );
  try {
    await library.addStreamed(song, cover: streams.keptCoverFor);
  } catch (e) {
    logW('[Library] adding ${song.youtubeId}: $e');
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(tr.couldntAdd(song.title))));
  }
}

/// Downloads a song heard by streaming into the library (kept there without
/// its file, only gets it), telling the user how it went.
///
/// [context] must outlive the download (a screen's, not a list row's).
Future<void> downloadStreamedSong(BuildContext context, Song song) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = await context.read<SongDownloads>().download(
    SongDownloads.linkFor(song.youtubeId),
    title: song.title,
    author: song.author,
    artUrl: _webCover(context, song),
  );
  messenger
    ..clearSnackBars()
    ..showSnackBar(messageBar(message));
}

/// [song]'s cover for the downloads list: its web address if known, else
/// the copy saved on the device (a queue restored after a restart no longer
/// knows the web one).
String? _webCover(BuildContext context, Song song) {
  final art = song.thumbnailUrl;
  if (art != null && art.startsWith('http')) return art;
  return context.read<StreamSongs>().coverUrlOf(song.youtubeId) ?? art;
}

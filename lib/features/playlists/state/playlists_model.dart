// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../../core/database/database.service.dart';
import '../../../core/database/settings_service.dart';
import '../../../core/models/playlist.dart';
import '../../../core/models/song.dart';
import '../../../core/utils/text_search.dart';
import '../../library/state/library_model.dart';
import '../data/playlist_covers.dart';

enum PlaylistSort { dateCreated, name, songCount }

/// The user's playlists, with the filter and sort they picked, and the
/// playlist that is open (with its songs).
///
/// Shared by every shell. The sort is saved in the settings; the filter
/// lasts while the app runs.
class PlaylistsModel extends ChangeNotifier {
  PlaylistsModel(
    this._settings, {
    DatabaseService? db,
    PlaylistCovers covers = const PlaylistCovers(),
  }) : _db = db ?? DatabaseService(),
       _covers = covers,
       _sort =
           PlaylistSort.values.asNameMap()[_settings.playlistSort] ??
           PlaylistSort.dateCreated,
       _ascending = _settings.playlistSortAscending ?? false;

  final SettingsService _settings;
  final DatabaseService _db;
  final PlaylistCovers _covers;

  List<Playlist> _playlists = [];
  String _filter = '';
  PlaylistSort _sort;
  // The default is newest first.
  bool _ascending;

  Playlist? _open;
  List<Song> _openSongs = [];

  /// Every playlist, as the database lists them.
  List<Playlist> get playlists => UnmodifiableListView(_playlists);
  String get filter => _filter;
  PlaylistSort get sort => _sort;
  bool get ascending => _ascending;

  /// The playlist on screen, if any, and its songs in order.
  Playlist? get open => _open;
  List<Song> get openSongs => UnmodifiableListView(_openSongs);

  /// The playlists that match the filter, in the chosen order.
  List<Playlist> get visiblePlaylists {
    final q = foldForSearch(_filter);
    final list = q.isEmpty
        ? List.of(_playlists)
        : _playlists.where((pl) => foldForSearch(pl.name).contains(q)).toList();
    // Ascending order first, then flipped for descending.
    int oldestFirst(Playlist a, Playlist b) =>
        a.createdAt.compareTo(b.createdAt);
    switch (_sort) {
      case PlaylistSort.dateCreated:
        list.sort(oldestFirst);
      case PlaylistSort.name:
        list.sort(
          (a, b) => foldForSearch(a.name).compareTo(foldForSearch(b.name)),
        );
      case PlaylistSort.songCount:
        list.sort((a, b) {
          final bySize = (a.songCount ?? 0).compareTo(b.songCount ?? 0);
          return bySize != 0 ? bySize : oldestFirst(a, b);
        });
    }
    return _ascending ? list : list.reversed.toList();
  }

  /// Reads the playlists (with their song counts and covers) again.
  Future<void> load() async {
    _playlists = await _db.getAllPlaylists();
    notifyListeners();
  }

  /// [load], and the open playlist's songs too.
  Future<void> refresh() async {
    final id = _open?.id;
    if (id != null) {
      final songs = await readSongs(id);
      if (_open?.id == id) _openSongs = songs;
    }
    await load();
  }

  void setFilter(String filter) {
    if (filter == _filter) return;
    _filter = filter;
    notifyListeners();
  }

  /// Changes the order at once; the returned future finishes when it's saved.
  Future<void> setSort(PlaylistSort sort, {required bool ascending}) {
    _sort = sort;
    _ascending = ascending;
    notifyListeners();
    return _settings.setPlaylistSort(sort.name, ascending: ascending);
  }

  /// The playlist with [id], or null if there's none (deleted).
  Playlist? byId(int id) => _playlists.where((p) => p.id == id).firstOrNull;

  /// [id]'s songs, in order, read from the database.
  Future<List<Song>> readSongs(int id) => _db.getPlaylistSongs(id);

  /// Makes [playlist] (with its [songs]) the open one; null closes it.
  void setOpen(Playlist? playlist, List<Song> songs) {
    if (playlist == null && _open == null && _openSongs.isEmpty) return;
    _open = playlist;
    _openSongs = List.of(songs);
    notifyListeners();
  }

  Future<Playlist> create(String name) async {
    final playlist = await _db.createPlaylist(name);
    _playlists.insert(0, playlist);
    notifyListeners();
    return playlist;
  }

  /// The songs in [id] that are in no other playlist.
  Future<List<Song>> songsOnlyIn(int id) => _db.getSongsOnlyIn(id);

  Future<void> delete(int id) async {
    final cover = byId(id)?.coverPath;
    await _db.deletePlaylist(id);
    _playlists.removeWhere((p) => p.id == id);
    notifyListeners();
    await _covers.delete(cover);
  }

  /// Lets the user pick an image for a cover; its path, or null.
  Future<String?> pickCover() => _covers.pick();

  /// Saves [id]'s name and description, and its cover: [newCover], an image
  /// the user picked (copied into the app); or, with [songCovers], the one
  /// made from its songs again. Neither: the cover stays.
  Future<void> editDetails(
    int id, {
    required String name,
    required String? description,
    String? newCover,
    bool songCovers = false,
  }) async {
    final old = byId(id) ?? (_open?.id == id ? _open : null);
    if (old == null) return;
    final coverPath = newCover != null
        ? await _covers.save(id, newCover)
        : songCovers
        ? null
        : old.coverPath;
    await _db.updatePlaylistDetails(
      id,
      name: name,
      description: description,
      coverPath: coverPath,
    );
    final edited = old.withDetails(
      name: name,
      description: description,
      coverPath: coverPath,
    );
    _playlists = [for (final p in _playlists) p.id == id ? edited : p];
    if (_open?.id == id) {
      _open = _open!.withDetails(
        name: name,
        description: description,
        coverPath: coverPath,
      );
    }
    notifyListeners();
    if (coverPath != old.coverPath) await _covers.delete(old.coverPath);
  }

  /// Adds the song to the playlist (and to the open list, if it's that
  /// one), then refreshes counts and covers.
  Future<void> addSong(int playlistId, int songId) async {
    await _db.addSongToPlaylist(playlistId, songId);
    if (_open?.id == playlistId) _openSongs = await readSongs(playlistId);
    await load();
  }

  /// Takes the song out of the playlist (and of the open list, if it's
  /// that one), then refreshes counts and covers.
  Future<void> removeSong(int playlistId, int songId) async {
    await _db.removeSongFromPlaylist(playlistId, songId);
    if (_open?.id == playlistId) {
      _openSongs.removeWhere((s) => s.id == songId);
      notifyListeners();
    }
    await load();
  }

  /// A song deleted from the library: drops it from the open list (the
  /// database already took it out of every playlist).
  void dropSong(Song song) {
    final before = _openSongs.length;
    _openSongs.removeWhere((s) => LibraryModel.isSameSong(s, song));
    if (_openSongs.length != before) notifyListeners();
  }

  /// A song's new title and artist, shown in the open list.
  void updateSongMeta(
    String youtubeId, {
    required String title,
    required String author,
  }) {
    final i = _openSongs.indexWhere((s) => s.youtubeId == youtubeId);
    if (i == -1) return;
    _openSongs[i] = _openSongs[i].copyWith(title: title, author: author);
    notifyListeners();
  }
}

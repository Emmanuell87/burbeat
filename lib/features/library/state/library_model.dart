// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../core/database/database.service.dart';
import '../../../core/database/settings_service.dart';
import '../../../core/models/song.dart';
import '../../../core/utils/text_search.dart';

enum LibrarySort { dateAdded, title, artist }

/// The songs in the library, with the filter and sort the user picked.
///
/// Shared by every shell. The sort is saved in the settings; the filter
/// lasts while the app runs.
class LibraryModel extends ChangeNotifier {
  LibraryModel(this._settings, {DatabaseService? db})
    : _db = db ?? DatabaseService(),
      _sort =
          LibrarySort.values.asNameMap()[_settings.librarySort] ??
          LibrarySort.dateAdded,
      _ascending = _settings.librarySortAscending ?? false;

  final SettingsService _settings;
  final DatabaseService _db;

  List<Song> _songs = [];
  String _filter = '';
  LibrarySort _sort;
  // The default is newest first.
  bool _ascending;

  /// Every song, newest first.
  List<Song> get songs => UnmodifiableListView(_songs);
  String get filter => _filter;
  LibrarySort get sort => _sort;
  bool get ascending => _ascending;

  /// The songs that match the filter, in the chosen order.
  List<Song> get visibleSongs => _inOrder(_filter);

  /// Every song, in the chosen order (whatever the filter).
  List<Song> get orderedSongs => _inOrder('');

  /// The songs that match [text] as the filter would, for the general search:
  /// first the ones whose title starts with it, then the ones with it at the
  /// start of a word, then the rest. None for an empty text.
  List<Song> matching(String text) {
    final q = foldForSearch(text).trim();
    if (q.isEmpty) return const [];
    final byRank = List.generate(4, (_) => <Song>[]);
    for (final s in _matches(text)) {
      final title = foldForSearch(s.title);
      final rank = title.startsWith(q)
          ? 0
          : title.contains(' $q')
          ? 1
          : title.contains(q)
          ? 2
          : 3;
      byRank[rank].add(s);
    }
    return byRank.expand((l) => l).toList();
  }

  /// The songs with every word of [text] in their title or artist.
  List<Song> _matches(String text) {
    final matches = textMatcher(text);
    return _songs.where((s) => matches('${s.title} ${s.author}')).toList();
  }

  List<Song> _inOrder(String filter) {
    var list = _matches(filter);
    // Ascending order first, then flipped for descending.
    switch (_sort) {
      case LibrarySort.title:
        list.sort(
          (a, b) => foldForSearch(a.title).compareTo(foldForSearch(b.title)),
        );
      case LibrarySort.artist:
        list.sort(
          (a, b) => foldForSearch(a.author).compareTo(foldForSearch(b.author)),
        );
      case LibrarySort.dateAdded:
        list = list.reversed.toList(); // _songs is newest first
    }
    return _ascending ? list : list.reversed.toList();
  }

  /// Reads the songs from the database.
  Future<void> load() async {
    _songs = await _db.getAllSongs();
    notifyListeners();
  }

  void setFilter(String filter) {
    if (filter == _filter) return;
    _filter = filter;
    notifyListeners();
  }

  /// Changes the order at once; the returned future finishes when it's saved.
  Future<void> setSort(LibrarySort sort, {required bool ascending}) {
    _sort = sort;
    _ascending = ascending;
    notifyListeners();
    return _settings.setLibrarySort(sort.name, ascending: ascending);
  }

  /// Whether the library has the song with [youtubeId].
  bool has(String youtubeId) => _songs.any((s) => s.youtubeId == youtubeId);

  /// Where the song with [youtubeId] is saved now (null if it isn't in the
  /// library). A queue may hold a song from before its file changed.
  String? fileOf(String youtubeId) => find(youtubeId)?.filePath;

  /// The quality a download is saved in, from its file's name: "high"
  /// (`<id>.opus`), "normal" or "low" (`<id>.normal.opus`…), "m4a" (saved
  /// before downloads kept YouTube's own audio, or a song with no Opus).
  /// Null for files added by hand.
  static String? downloadQualityOf(Song song) {
    if (song.isLocalImport) return null;
    final id = song.youtubeId;
    final base = p.basenameWithoutExtension(song.filePath);
    switch (p.extension(song.filePath).toLowerCase()) {
      case '.m4a':
        return base == id ? 'm4a' : null;
      case '.opus':
        if (base == id) return 'high';
        for (final q in const ['normal', 'low']) {
          if (base == '$id.$q') return q;
        }
    }
    return null;
  }

  /// Downloads not saved in [quality] ("high", "normal" or "low").
  List<Song> downloadsNotIn(String quality) => [
    for (final s in _songs)
      if (downloadQualityOf(s) case final q? when q != quality) s,
  ];

  /// Points the song with [youtubeId] at [filePath] (saved and in the
  /// database) and deletes its old file.
  Future<void> replaceFile(String youtubeId, String filePath) async {
    final i = _songs.indexWhere((s) => s.youtubeId == youtubeId);
    await _db.updateSongFile(youtubeId, filePath);
    if (i == -1) return;
    final old = _songs[i].filePath;
    _songs[i] = _songs[i].copyWith(filePath: filePath);
    notifyListeners();
    if (old != filePath) await _db.deleteUnusedFile(old);
  }

  /// A song just downloaded or imported (already in the database).
  void add(Song song) {
    _songs.insert(0, song);
    notifyListeners();
  }

  /// Keeps [song], heard by streaming, in the library without downloading
  /// it: it plays from the PC or by streaming, and can be downloaded later.
  /// Its cover is saved a moment later with [cover] (its path, or null).
  /// False if the library had it already.
  Future<bool> addStreamed(
    Song song, {
    Future<String?> Function(String youtubeId)? cover,
  }) async {
    final id = song.youtubeId;
    if (has(id) || await _db.existsByYoutubeId(id)) return false;
    // Not the streamed songs' own cover: those get trimmed.
    final bare = Song.stream(
      youtubeId: id,
      title: song.title,
      author: song.author,
      duration: song.duration,
    );
    add(bare.copyWith(id: await _db.insertSong(bare)));
    if (cover != null) await coverLater(id, cover);
    return true;
  }

  /// Gives the song [id] the cover [cover] finds, if it does.
  Future<void> coverLater(
    String id,
    Future<String?> Function(String youtubeId) cover,
  ) async {
    final path = await cover(id);
    final i = _songs.indexWhere((s) => s.youtubeId == id);
    if (path == null || i == -1) return;
    await _db.updateSongCover(id, path);
    _songs[i] = _songs[i].copyWith(thumbnailUrl: path);
    notifyListeners();
  }

  /// The library's song with [youtubeId], or null.
  Song? find(String youtubeId) {
    for (final s in _songs) {
      if (s.youtubeId == youtubeId) return s;
    }
    return null;
  }

  /// Deletes [song]'s audio file, artwork and database row (which also
  /// takes it out of every playlist). A file another song uses stays. The
  /// list keeps it until [remove].
  Future<void> deleteFromDisk(Song song) async {
    try {
      if (song.id != null) {
        await _db.deleteSong(song.id!);
      } else {
        await _db.deleteByYoutubeId(song.youtubeId);
      }
    } catch (e) {
      debugPrint('[Delete] DB error: $e');
    }
    await _db.deleteUnusedFile(song.filePath);
    await _db.deleteUnusedFile(song.thumbnailUrl);
  }

  /// Takes [song] out of the list.
  void remove(Song song) => removeAll([song]);

  /// Takes [songs] out of the list.
  void removeAll(List<Song> songs) {
    _songs.removeWhere((s) => songs.any((gone) => isSameSong(s, gone)));
    notifyListeners();
  }

  /// Saves a new title and artist for the song with [youtubeId].
  Future<void> updateMeta(
    String youtubeId, {
    required String title,
    required String author,
  }) async {
    await _db.updateSongMeta(youtubeId, title: title, author: author);
    final i = _songs.indexWhere((s) => s.youtubeId == youtubeId);
    if (i == -1) return;
    _songs[i] = _songs[i].copyWith(title: title, author: author);
    notifyListeners();
  }

  /// Same song: by database id, or by YouTube id when [b] has none.
  static bool isSameSong(Song a, Song b) =>
      (b.id != null && a.id == b.id) ||
      (b.id == null && a.youtubeId == b.youtubeId);
}

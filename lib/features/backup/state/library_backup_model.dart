// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../../core/database/database.service.dart';
import '../../../core/database/settings_service.dart';
import '../../../core/l10n/language.dart';
import '../../../core/utils/logging.dart';
import '../../downloads/data/download_service.dart';
import '../../downloads/state/song_downloads.dart';
import '../../library/state/library_model.dart';
import '../../playlists/state/playlists_model.dart';
import '../data/library_backup.dart';

/// What importing a backup would do, to show before doing it: [merging]
/// are its playlists that join one of the same name here, and [restoredInto]
/// the playlist the downloaded songs also go to.
typedef BackupPlan = ({
  int songs,
  int alreadyHere,
  int toDownload,
  int fromFiles,
  int playlists,
  List<String> merging,
  String? restoredInto,
});

/// "Restored · 14 Dec": where the songs a restore downloads also go, so
/// they can be told apart from the rest.
String restoredPlaylistName(DateTime day) => tr.restoredOn(day);

/// Exports the library as a list, and restores one: its playlists at once,
/// its missing songs one at a time through [SongDownloads].
///
/// What's left to restore is saved, so closing the app (or the server going
/// away) only pauses it: it goes on when the app opens or comes back.
class LibraryBackupModel extends ChangeNotifier {
  LibraryBackupModel({
    required SettingsService settings,
    required LibraryModel library,
    required PlaylistsModel playlists,
    required SongDownloads downloads,
    required DownloadService api,
    DatabaseService? db,
  }) : _settings = settings,
       _library = library,
       _playlists = playlists,
       _downloads = downloads,
       _api = api,
       _db = db ?? DatabaseService() {
    _read();
  }

  final SettingsService _settings;
  final LibraryModel _library;
  final PlaylistsModel _playlists;
  final SongDownloads _downloads;
  final DownloadService _api;
  final DatabaseService _db;

  /// Songs still to download, in order.
  List<BackupSong> _left = [];

  /// Songs that couldn't be downloaded (or came from a file).
  List<BackupSong> _failed = [];

  /// The restored playlists (database ids) and the backup's songs in each.
  List<({int id, List<String> songIds})> _targets = [];

  /// The playlist the downloaded songs also go to: made when the first one
  /// arrives, so a restore where nothing arrives leaves none.
  String? _restoredName;
  int? _restoredId;

  /// The songs to download, in the backup's order, for that playlist.
  List<String> _restoredOrder = [];

  int _total = 0;
  String? _current;
  bool _running = false;
  bool _disposed = false;
  AppLifecycleListener? _lifecycle;

  /// Grows when the restore is discarded, so a run in progress ends.
  int _generation = 0;

  bool get isRunning => _running;

  /// Paused because YouTube gives no songs now (not the server away).
  bool get blocked => _blocked;
  bool _blocked = false;

  /// Songs still to download, out of [total].
  int get left => _left.length;
  int get total => _total;
  int get done => _total - _left.length;
  List<BackupSong> get failed => List.unmodifiable(_failed);

  /// Goes on with an unfinished restore, now and whenever the app comes back.
  void start() {
    _lifecycle ??= AppLifecycleListener(onResume: resume);
    unawaited(resume());
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycle?.dispose();
    super.dispose();
  }

  // ── Export ──────────────────────────────────────────────────────────────

  /// The library as it is now.
  Future<LibraryBackup> snapshot() async {
    final lyrics = await _db.getAllSyncedLyrics();
    final songs = await _db.getAllSongs(); // newest first
    final playlists = await _db.getAllPlaylists();
    return LibraryBackup(
      songs: [
        for (final s in songs.reversed)
          BackupSong(
            id: s.youtubeId,
            title: s.title,
            author: s.author,
            lyrics: lyrics[s.youtubeId],
          ),
      ],
      playlists: [
        for (final p in playlists)
          BackupPlaylist(
            name: p.name,
            createdAt: p.createdAt,
            description: p.description,
            songIds: [
              for (final s in await _db.getPlaylistSongs(p.id!)) s.youtubeId,
            ],
          ),
      ],
    );
  }

  // ── Restore ─────────────────────────────────────────────────────────────

  Future<BackupPlan> plan(LibraryBackup backup) async {
    final here = {for (final s in await _db.getAllSongs()) s.youtubeId};
    final missing = backup.songs.where((s) => !here.contains(s.id)).toList();
    final fromFiles = missing.where((s) => s.isLocalImport).length;
    final names = [for (final p in await _db.getAllPlaylists()) p.name];
    final merging = <String>[];
    for (final p in backup.playlists) {
      // As restore() does: each one here takes only one.
      if (names.remove(p.name)) merging.add(p.name);
    }
    final toDownload = missing.length - fromFiles;
    return (
      songs: backup.songs.length,
      alreadyHere: backup.songs.length - missing.length,
      toDownload: toDownload,
      fromFiles: fromFiles,
      playlists: backup.playlists.length,
      merging: merging,
      restoredInto: toDownload == 0
          ? null
          : _restoredName ?? restoredPlaylistName(DateTime.now()),
    );
  }

  /// Adds [backup] to the library; nothing is removed or replaced. A
  /// playlist joins the one with the same name, if there is one. Completes
  /// once the playlists are in and the missing songs queued.
  Future<void> restore(LibraryBackup backup) async {
    final here = {for (final s in await _db.getAllSongs()) s.youtubeId};
    final existing = await _db.getAllPlaylists();
    for (final p in backup.playlists) {
      // Taken out once used: two playlists may share a name.
      final i = existing.indexWhere((e) => e.name == p.name);
      final id = i >= 0
          ? existing.removeAt(i).id!
          : (await _db.createPlaylist(
              p.name,
              createdAt: p.createdAt,
              description: p.description,
            )).id!;
      _targets.add((id: id, songIds: p.songIds));
      for (final songId in p.songIds) {
        if (here.contains(songId)) {
          await _db.placeInPlaylist(id, songId, order: p.songIds);
        }
      }
    }

    // On top of an unfinished restore, if there's one.
    final ids = {for (final s in backup.songs) s.id};
    _left.removeWhere((s) => ids.contains(s.id));
    _failed.removeWhere((s) => ids.contains(s.id));
    for (final song in backup.songs) {
      if (here.contains(song.id)) continue;
      (song.isLocalImport ? _failed : _left).add(song);
      if (!song.isLocalImport && !_restoredOrder.contains(song.id)) {
        _restoredOrder.add(song.id);
      }
    }
    if (_left.isNotEmpty) {
      _restoredName ??= restoredPlaylistName(DateTime.now());
    }
    _total = _left.length;
    await _save();
    await _playlists.refresh();
    _notify();
    unawaited(resume());
  }

  /// Downloads what's left, until it's done or the server doesn't answer.
  Future<void> resume() async {
    if (_running || _left.isEmpty) return;
    _running = true;
    _blocked = false;
    _notify();
    final generation = _generation;
    bool stopped() => _disposed || generation != _generation;
    try {
      if (!await _api.checkHealth()) return;
      while (!stopped() && _left.isNotEmpty) {
        final song = _left.first;
        _current = song.id;
        if (!await _db.existsByYoutubeId(song.id)) {
          await _downloads.download(
            SongDownloads.linkFor(song.id),
            quiet: true,
          );
          final arrived = await _db.existsByYoutubeId(song.id);
          if (arrived) {
            await _applyDetails(song);
            await _addToRestored(song.id);
          } else {
            if (stopped()) return;
            // The server went away, or it's only this song?
            if (!await _api.checkHealth()) return;
            if (stopped()) return;
            // YouTube gives none now: they wait, they haven't failed.
            if (_downloads.stopped != null) {
              _blocked = true;
              return;
            }
            _failed.add(song);
          }
        }
        if (stopped()) return;
        await _place(song.id);
        if (stopped()) return;
        _left.removeWhere((s) => s.id == song.id);
        await _save();
        await _library.load();
        await _playlists.refresh();
        _notify();
      }
    } catch (e) {
      logW('[Backup] restore paused: $e');
    } finally {
      _current = null;
      _running = false;
      _notify();
      // Discarded and started again meanwhile.
      if (!_disposed && generation != _generation) unawaited(resume());
    }
  }

  /// Tries again the songs that failed, with what's left.
  Future<void> retry() async {
    _left = [..._left, ..._failed.where((s) => !s.isLocalImport)];
    _failed.removeWhere((s) => !s.isLocalImport);
    _total = _left.length;
    await _save();
    _notify();
    await resume();
  }

  /// Forgets what's left and what failed; what's already restored stays.
  Future<void> discard() async {
    _generation++;
    final current = _current;
    _left = [];
    _failed = [];
    _forgetRestored();
    _targets = [];
    _total = 0;
    if (current != null) _downloads.cancel(current);
    await _save();
    _notify();
  }

  /// The title, artist and lyrics it had (the user may have edited them).
  Future<void> _applyDetails(BackupSong song) async {
    await _db.updateSongMeta(song.id, title: song.title, author: song.author);
    final lyrics = song.lyrics;
    if (lyrics != null) await _db.saveSyncedLyrics(song.id, lyrics);
  }

  Future<void> _addToRestored(String songId) async {
    final name = _restoredName;
    if (name == null) return;
    var id = _restoredId;
    if (id == null) {
      // Imported twice the same day: the same one.
      final same = (await _db.getAllPlaylists()).where((p) => p.name == name);
      id = same.firstOrNull?.id ?? (await _db.createPlaylist(name)).id!;
      _restoredId = id;
    }
    // If it was deleted meanwhile, it stays deleted.
    await _db.placeInPlaylist(id, songId, order: _restoredOrder);
  }

  void _forgetRestored() {
    _restoredName = null;
    _restoredId = null;
    _restoredOrder = [];
  }

  Future<void> _place(String songId) async {
    for (final t in _targets) {
      if (t.songIds.contains(songId)) {
        await _db.placeInPlaylist(t.id, songId, order: t.songIds);
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ── Saved progress ──────────────────────────────────────────────────────

  Future<void> _save() {
    if (_left.isEmpty && _failed.isEmpty) {
      _targets = [];
      _forgetRestored();
      return _settings.setPendingRestore(null);
    }
    return _settings.setPendingRestore(
      jsonEncode({
        'total': _total,
        'left': [for (final s in _left) s.toJson()],
        'failed': [for (final s in _failed) s.toJson()],
        'playlists': [
          for (final t in _targets) {'id': t.id, 'songs': t.songIds},
        ],
        'restored': {
          'name': _restoredName,
          'id': _restoredId,
          'songs': _restoredOrder,
        },
      }),
    );
  }

  void _read() {
    final saved = _settings.pendingRestore;
    if (saved == null) return;
    try {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      List<BackupSong> songs(String key) => [
        for (final s in json[key] as List) ?BackupSong.tryParse(s),
      ];
      _left = songs('left');
      _failed = songs('failed');
      _total = json['total'] as int;
      _targets = [
        for (final t in json['playlists'] as List)
          (
            id: (t as Map)['id'] as int,
            songIds: (t['songs'] as List).cast<String>(),
          ),
      ];
      final restored = json['restored'] as Map?;
      if (restored != null) {
        _restoredName = restored['name'] as String?;
        _restoredId = restored['id'] as int?;
        _restoredOrder = (restored['songs'] as List).cast<String>();
      }
    } catch (e) {
      logW('[Backup] dropping an unreadable restore: $e');
      _forgetRestored();
      _left = [];
      _failed = [];
      _targets = [];
      _total = 0;
    }
  }
}

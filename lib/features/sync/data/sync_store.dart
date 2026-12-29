// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database.service.dart';
import '../../../core/database/library_files.dart';
import '../../../core/models/song.dart';

/// One device's library as the shared library sees it: songs by YouTube
/// id, playlists by their [uid], and each playlist's songs with their place
/// (keys "<playlist uid>|<youtube id>"). Files added by hand (local imports)
/// stay on their device and aren't in it.
class SyncSnapshot {
  const SyncSnapshot({
    required this.songs,
    required this.playlists,
    required this.entries,
    required this.playlistTimes,
    required this.files,
  });

  /// Each item's content, as JSON (two equal strings: nothing changed).
  final Map<String, String> songs;
  final Map<String, String> playlists;
  final Map<String, String> entries;

  /// When each playlist's details last changed here (ms).
  final Map<String, int> playlistTimes;

  /// Each downloaded song's file on this device.
  final Map<String, String> files;

  Map<String, Map<String, String>> get byKind => {
    'songs': songs,
    'playlists': playlists,
    'entries': entries,
  };
}

/// What changed on the PC since the last sync (the server's rows).
typedef RemoteChanges = ({
  List<Map<String, dynamic>> songs,
  List<Map<String, dynamic>> playlists,
  List<Map<String, dynamic>> entries,
});

/// The database side of syncing: reading this device's library as a
/// [SyncSnapshot], remembering the last one synced, and applying what other
/// devices changed.
class SyncStore {
  SyncStore([DatabaseService? db]) : _db = db ?? DatabaseService();

  final DatabaseService _db;

  static bool _shared(String youtubeId) => !youtubeId.startsWith('lcl');

  Future<SyncSnapshot> snapshot() async => _read(await _db.database);

  static Future<SyncSnapshot> _read(DatabaseExecutor db) async {
    final songs = <String, String>{};
    final files = <String, String>{};
    for (final r in await db.query(
      'songs',
      columns: [
        'youtubeId',
        'title',
        'author',
        'duration',
        'thumbnailUrl',
        'filePath',
      ],
    )) {
      final id = r['youtubeId'] as String;
      if (!_shared(id)) continue;
      final thumb = r['thumbnailUrl'] as String?;
      songs[id] = jsonEncode({
        'title': r['title'],
        'author': r['author'],
        'duration': r['duration'] ?? 0,
        if (thumb != null && thumb.startsWith('http')) 'thumbnail': thumb,
      });
      final path = LibraryFiles.toFull(r['filePath'] as String)!;
      if (!path.startsWith(Song.streamPrefix)) files[id] = path;
    }
    final playlists = <String, String>{};
    final times = <String, int>{};
    for (final r in await db.query('playlists')) {
      final uid = r['uid'] as String?;
      if (uid == null) continue;
      playlists[uid] = jsonEncode({
        'name': r['name'],
        'description': r['description'],
        'created_at': r['createdAt'],
      });
      times[uid] = (r['updatedAt'] as int?) ?? (r['createdAt'] as int);
    }
    final entries = <String, String>{};
    final rows = await db.rawQuery('''
      SELECT p.uid AS uid, s.youtubeId AS song FROM playlist_songs ps
      JOIN playlists p ON p.id = ps.playlistId
      JOIN songs s ON s.id = ps.songId
      WHERE p.uid IS NOT NULL
      ORDER BY ps.playlistId, ps.position, ps.id
    ''');
    final place = <String, int>{};
    for (final r in rows) {
      final uid = r['uid'] as String;
      final song = r['song'] as String;
      final at = place[uid] = (place[uid] ?? -1) + 1;
      if (_shared(song)) entries['$uid|$song'] = '$at';
    }
    return SyncSnapshot(
      songs: songs,
      playlists: playlists,
      entries: entries,
      playlistTimes: times,
      files: files,
    );
  }

  /// The snapshot last synced (empty: never).
  Future<Map<String, Map<String, String>>> base() async {
    final db = await _db.database;
    final out = {
      'songs': <String, String>{},
      'playlists': <String, String>{},
      'entries': <String, String>{},
    };
    for (final r in await db.query('sync_base')) {
      out[r['kind'] as String]?[r['key'] as String] = r['value'] as String;
    }
    return out;
  }

  static Future<void> _saveBase(
    Transaction txn,
    Map<String, Map<String, String>> base,
  ) async {
    await txn.delete('sync_base');
    final batch = txn.batch();
    base.forEach((kind, items) {
      items.forEach((key, value) {
        batch.insert('sync_base', {'kind': kind, 'key': key, 'value': value});
      });
    });
    await batch.commit(noResult: true);
  }

  /// Whether something here isn't on the PC yet.
  Future<bool> hasChanges() async {
    final here = (await snapshot()).byKind;
    final last = await base();
    return here.keys.any((kind) => !mapEquals(here[kind], last[kind]));
  }

  /// Forgets what was synced (unpairing): the next pairing sends it all.
  Future<void> clearBase() async {
    final db = await _db.database;
    await db.delete('sync_base');
  }

  /// Applies the PC's answer to [sent]: the other devices' changes, and this
  /// one's own, which it repeats. What was changed here since then is newer:
  /// it stays, and is left to be sent the next time. The rest is remembered
  /// as synced. Returns the files of songs removed from the library (to
  /// delete), and whether anything changed.
  Future<({List<String> deleteFiles, bool changed})> apply(
    RemoteChanges changes, {
    required SyncSnapshot sent,
  }) async {
    final db = await _db.database;
    final deleteFiles = <String>[];
    var changed = false;
    await db.transaction((txn) async {
      final before = (await _read(txn)).byKind;
      final newer = {
        for (final MapEntry(key: kind, value: then) in sent.byKind.entries)
          kind: {
            for (final key in {...then.keys, ...before[kind]!.keys})
              if (then[key] != before[kind]![key]) key,
          },
      };

      for (final s in changes.songs) {
        final id = s['id'] as String;
        if (!_shared(id) || newer['songs']!.contains(id)) continue;
        final rows = await txn.query(
          'songs',
          columns: [
            'id',
            'filePath',
            'thumbnailUrl',
            'title',
            'author',
            'duration',
          ],
          where: 'youtubeId = ?',
          whereArgs: [id],
        );
        final local = rows.firstOrNull;
        if (s['removed'] == true) {
          if (local == null) continue;
          final path = LibraryFiles.toFull(local['filePath'] as String)!;
          if (!path.startsWith(Song.streamPrefix)) deleteFiles.add(path);
          await txn.delete('songs', where: 'id = ?', whereArgs: [local['id']]);
          changed = true;
          continue;
        }
        final thumb = s['thumbnail'] as String?;
        final duration = (s['duration'] as num?)?.toInt() ?? 0;
        if (local == null) {
          await txn.insert('songs', {
            'youtubeId': id,
            'title': s['title'],
            'author': s['author'],
            'filePath': '${Song.streamPrefix}$id',
            'thumbnailUrl': thumb,
            'duration': duration,
          });
          changed = true;
        } else {
          final update = {
            'title': s['title'],
            'author': s['author'],
            if (duration > 0) 'duration': duration,
            if (local['thumbnailUrl'] == null && thumb != null)
              'thumbnailUrl': thumb,
          };
          if (update.entries.any((e) => local[e.key] != e.value)) {
            await txn.update(
              'songs',
              update,
              where: 'id = ?',
              whereArgs: [local['id']],
            );
            changed = true;
          }
        }
      }

      for (final p in changes.playlists) {
        final uid = p['uid'] as String;
        if (newer['playlists']!.contains(uid)) continue;
        if (p['removed'] == true) {
          changed |=
              await txn.delete(
                'playlists',
                where: 'uid = ?',
                whereArgs: [uid],
              ) >
              0;
          continue;
        }
        final values = {
          'name': p['name'],
          'description': p['description'],
          'updatedAt': p['updated_at'],
        };
        final n = await txn.update(
          'playlists',
          values,
          where: 'uid = ?',
          whereArgs: [uid],
        );
        if (n == 0) {
          await txn.insert('playlists', {
            ...values,
            'uid': uid,
            'createdAt': p['created_at'] ?? p['updated_at'],
          });
        }
        changed = true;
      }

      final touched = <int>{};
      for (final e in changes.entries) {
        if (newer['entries']!.contains('${e['playlist']}|${e['song']}')) {
          continue;
        }
        final pl = await txn.query(
          'playlists',
          columns: ['id'],
          where: 'uid = ?',
          whereArgs: [e['playlist']],
        );
        final song = await txn.query(
          'songs',
          columns: ['id'],
          where: 'youtubeId = ?',
          whereArgs: [e['song']],
        );
        if (pl.isEmpty || song.isEmpty) continue;
        final playlistId = pl.first['id'] as int;
        final songId = song.first['id'] as int;
        if (e['removed'] == true) {
          await txn.delete(
            'playlist_songs',
            where: 'playlistId = ? AND songId = ?',
            whereArgs: [playlistId, songId],
          );
        } else {
          final position = (e['position'] as num).toDouble();
          final n = await txn.update(
            'playlist_songs',
            {'position': position},
            where: 'playlistId = ? AND songId = ?',
            whereArgs: [playlistId, songId],
          );
          if (n == 0) {
            await txn.insert('playlist_songs', {
              'playlistId': playlistId,
              'songId': songId,
              'position': position,
            });
          }
        }
        touched.add(playlistId);
        changed = true;
      }
      // Places from the server may be fractions or tie (two devices added
      // a song at the same place): number them again, ties by YouTube id,
      // so every device ends up with the same order.
      for (final id in touched) {
        final rows = await txn.rawQuery(
          '''
          SELECT ps.id AS id FROM playlist_songs ps
          JOIN songs s ON s.id = ps.songId
          WHERE ps.playlistId = ?
          ORDER BY ps.position, s.youtubeId
          ''',
          [id],
        );
        final batch = txn.batch();
        for (var i = 0; i < rows.length; i++) {
          batch.update(
            'playlist_songs',
            {'position': i},
            where: 'id = ?',
            whereArgs: [rows[i]['id']],
          );
        }
        await batch.commit(noResult: true);
      }

      final base = (await _read(txn)).byKind;
      for (final MapEntry(key: kind, value: keys) in newer.entries) {
        for (final key in keys) {
          // Remembered as it isn't: there if it was removed, else missing.
          if (base[kind]!.remove(key) == null) base[kind]![key] = '';
        }
      }
      await _saveBase(txn, base);
    });
    return (deleteFiles: deleteFiles, changed: changed);
  }

  /// [youtubeId]'s cover here (a song from another device).
  Future<void> setCover(String youtubeId, String path) async {
    final db = await _db.database;
    await db.update(
      'songs',
      {'thumbnailUrl': LibraryFiles.toStored(path)},
      where: 'youtubeId = ?',
      whereArgs: [youtubeId],
    );
  }

  /// See [DatabaseService.deleteUnusedFile].
  Future<void> deleteUnusedFile(String path) => _db.deleteUnusedFile(path);

  /// Keeps [youtubeId] in the library without its file here (the download
  /// removed to free space): it plays from the PC or by streaming.
  Future<void> forgetFile(String youtubeId) async {
    final db = await _db.database;
    await db.update(
      'songs',
      {'filePath': '${Song.streamPrefix}$youtubeId'},
      where: 'youtubeId = ?',
      whereArgs: [youtubeId],
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }
}

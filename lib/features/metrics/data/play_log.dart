// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:sqflite/sqflite.dart';

import '../../../core/database/database.service.dart';
import '../../../core/database/library_files.dart';

/// A song as it was played: its YouTube id and its name then.
class PlayedSong {
  const PlayedSong({
    required this.youtubeId,
    required this.title,
    required this.author,
    this.thumbnail,
    required this.lastPlayed,
    this.plays = 1,
    this.listened = Duration.zero,
  });

  factory PlayedSong.fromRow(Map<String, Object?> r) => PlayedSong(
    youtubeId: r['youtubeId'] as String,
    title: r['title'] as String,
    author: r['author'] as String,
    thumbnail: LibraryFiles.toFull(r['thumbnail'] as String?),
    lastPlayed: DateTime.fromMillisecondsSinceEpoch(r['last'] as int),
    plays: (r['n'] as int?) ?? 1,
    listened: Duration(milliseconds: (r['ms'] as int?) ?? 0),
  );

  final String youtubeId;
  final String title;
  final String author;

  /// Its cover then: a file here or a web address (may be gone).
  final String? thumbnail;
  final DateTime lastPlayed;

  /// Times played and time listened, in the span asked for.
  final int plays;
  final Duration listened;
}

/// One play, as [PlayLog.add] keeps it.
class PlayRecord {
  const PlayRecord({
    required this.youtubeId,
    required this.title,
    required this.author,
    this.thumbnail,
    required this.startedAt,
    required this.listened,
    this.duration = Duration.zero,
    this.fromKind,
    this.fromName,
  });

  final String youtubeId;
  final String title;
  final String author;
  final String? thumbnail;
  final DateTime startedAt;
  final Duration listened;
  final Duration duration;

  /// The list it played from (QueueSource), if known.
  final String? fromKind;
  final String? fromName;

  Map<String, Object?> toRow() => {
    'youtubeId': youtubeId,
    'title': title,
    'author': author,
    'thumbnail': LibraryFiles.toStored(thumbnail),
    'startedAt': startedAt.millisecondsSinceEpoch,
    'listenedMs': listened.inMilliseconds,
    'durationMs': duration.inMilliseconds,
    'fromKind': fromKind,
    'fromName': fromName,
  };
}

/// What was listened to on this device (the `plays` table): a row per
/// play that lasted [PlayTracker.counts] or more.
class PlayLog {
  PlayLog({DatabaseService? db}) : _db = db ?? DatabaseService();

  final DatabaseService _db;

  Future<Database> get _database => _db.database;

  /// Keeps [play]; its row id, to [setListened] as it goes on.
  Future<int> add(PlayRecord play) async =>
      (await _database).insert('plays', play.toRow());

  Future<void> setListened(int row, Duration listened) async {
    await (await _database).update(
      'plays',
      {'listenedMs': listened.inMilliseconds},
      where: 'id = ?',
      whereArgs: [row],
    );
  }

  /// The songs played last, newest first, each once.
  Future<List<PlayedSong>> recent({int limit = 20}) async {
    // SQLite takes the other columns from the row with the MAX.
    final rows = await (await _database).rawQuery(
      '''
      SELECT youtubeId, title, author, thumbnail, MAX(startedAt) AS last
      FROM plays GROUP BY youtubeId ORDER BY last DESC LIMIT ?
      ''',
      [limit],
    );
    return [for (final r in rows) PlayedSong.fromRow(r)];
  }

  /// The songs played most since [since]: by times played, then by time
  /// listened.
  Future<List<PlayedSong>> top({
    required DateTime since,
    int limit = 20,
  }) async {
    final rows = await (await _database).rawQuery(
      '''
      SELECT youtubeId, title, author, thumbnail, MAX(startedAt) AS last,
        COUNT(*) AS n, SUM(listenedMs) AS ms
      FROM plays WHERE startedAt >= ?
      GROUP BY youtubeId ORDER BY n DESC, ms DESC, last DESC LIMIT ?
      ''',
      [since.millisecondsSinceEpoch, limit],
    );
    return [for (final r in rows) PlayedSong.fromRow(r)];
  }

  /// Plays and time listened since [since] (all of them if null).
  Future<({int plays, Duration listened})> totals({DateTime? since}) async {
    final rows = await (await _database).rawQuery(
      'SELECT COUNT(*) AS n, COALESCE(SUM(listenedMs), 0) AS ms FROM plays '
      'WHERE startedAt >= ?',
      [since?.millisecondsSinceEpoch ?? 0],
    );
    final r = rows.first;
    return (
      plays: r['n'] as int,
      listened: Duration(milliseconds: r['ms'] as int),
    );
  }

  /// Forgets every play (Settings).
  Future<void> clear() async => (await _database).delete('plays');
}

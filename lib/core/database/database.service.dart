// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';
import 'dart:math';

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'dart:developer' as developer;

import '../models/playlist.dart';
import '../models/song.dart';
import '../utils/logging.dart';
import 'library_files.dart';
import 'settings_service.dart';

class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();

  factory DatabaseService() => _instance;

  DatabaseService._internal() : _path = null;

  /// Its own database at [path], not the app's (tests: two devices).
  DatabaseService.at(String path) : _path = path;

  final String? _path;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _openDb();
    return _db!;
  }

  Future<Database> _openDb() async {
    final path = _path ?? join(await getDatabasesPath(), 'songs.db');
    developer.log('📂 Database path: $path', name: 'DB');

    return openDatabase(
      path,
      version: 11,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.rawQuery('PRAGMA journal_mode = WAL');
        await db.execute('PRAGMA synchronous = NORMAL');
      },
      onCreate: (db, version) async {
        await _createSchema(db);
        await _createPlaylistSchema(db);
        await _addPlaylistDetails(db);
        await _addSync(db);
        await SettingsService.createSchema(db);
        await _addLoudness(db);
        await addPlays(db);
        await _addSoundEnds(db);
        await _addLyricsTranslation(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createPlaylistSchema(db);
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE songs ADD COLUMN syncedLyrics TEXT');
        }
        if (oldVersion < 4) {
          await db.execute(
            'ALTER TABLE songs ADD COLUMN duration INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 5) await SettingsService.createSchema(db);
        if (oldVersion < 6) await _addPlaylistDetails(db);
        if (oldVersion < 7) await _addSync(db);
        if (oldVersion < 8) await _addLoudness(db);
        if (oldVersion < 9) await addPlays(db);
        if (oldVersion < 10) await _addSoundEnds(db);
        if (oldVersion < 11) await _addLyricsTranslation(db);
      },
    );
  }

  // NOTE: accept DatabaseExecutor so it works with both Database and Transaction
  Future<void> _createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE songs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        youtubeId TEXT NOT NULL UNIQUE,
        title TEXT NOT NULL,
        author TEXT NOT NULL,
        filePath TEXT NOT NULL,
        thumbnailUrl TEXT,
        duration INTEGER NOT NULL DEFAULT 0,
        syncedLyrics TEXT,
        CHECK (length(trim(youtubeId)) > 0),
        CHECK (length(trim(title)) > 0),
        CHECK (length(trim(author)) > 0),
        CHECK (length(trim(filePath)) > 0)
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_songs_title ON songs(title)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_songs_author ON songs(author)',
    );
  }

  Future<void> _createPlaylistSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS playlists (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        createdAt INTEGER NOT NULL,
        CHECK (length(trim(name)) > 0)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS playlist_songs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        playlistId INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
        songId INTEGER NOT NULL REFERENCES songs(id) ON DELETE CASCADE,
        position INTEGER NOT NULL DEFAULT 0,
        UNIQUE(playlistId, songId)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ps_playlist ON playlist_songs(playlistId, position)',
    );
  }

  /// A playlist's description and the image picked for its cover.
  Future<void> _addPlaylistDetails(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE playlists ADD COLUMN description TEXT');
    await db.execute('ALTER TABLE playlists ADD COLUMN coverPath TEXT');
  }

  /// The shared library: each playlist's id on every device ([uid]) and
  /// when its details last changed; what was last synced ([sync_base]).
  Future<void> _addSync(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE playlists ADD COLUMN uid TEXT');
    await db.execute('ALTER TABLE playlists ADD COLUMN updatedAt INTEGER');
    await db.execute(
      'UPDATE playlists SET uid = lower(hex(randomblob(8))), '
      'updatedAt = createdAt WHERE uid IS NULL',
    );
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_playlists_uid ON playlists(uid)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_base (
        kind TEXT NOT NULL,
        key TEXT NOT NULL,
        value TEXT NOT NULL,
        PRIMARY KEY (kind, key)
      )
    ''');
  }

  /// Each song's loudness, measured by the PC (see LoudnessBook): by
  /// YouTube id, also for songs not in the library (streamed ones).
  Future<void> _addLoudness(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS loudness (
        id TEXT PRIMARY KEY,
        i REAL NOT NULL,
        peak REAL NOT NULL
      )
    ''');
  }

  /// Where each song's sound starts and stops (seconds), measured with its
  /// loudness: the silence at its ends is skipped. soundStart null: not
  /// measured yet (songs measured before this); soundEnd null: to the end.
  Future<void> _addSoundEnds(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE loudness ADD COLUMN soundStart REAL');
    await db.execute('ALTER TABLE loudness ADD COLUMN soundEnd REAL');
  }

  /// The translation of each song's lyrics, as the lyrics model saves it.
  Future<void> _addLyricsTranslation(DatabaseExecutor db) =>
      db.execute('ALTER TABLE songs ADD COLUMN lyricsTranslation TEXT');

  /// What was listened to here, one row per play (see PlayLog): by YouTube
  /// id, with the song's name as it played (streamed songs aren't in the
  /// library).
  static Future<void> addPlays(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS plays (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        youtubeId TEXT NOT NULL,
        title TEXT NOT NULL,
        author TEXT NOT NULL,
        thumbnail TEXT,
        startedAt INTEGER NOT NULL,
        listenedMs INTEGER NOT NULL,
        durationMs INTEGER NOT NULL DEFAULT 0,
        fromKind TEXT,
        fromName TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS plays_started ON plays(startedAt)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS plays_song ON plays(youtubeId)',
    );
  }

  /// A new playlist's id on every device.
  static String newUid() {
    final r = Random.secure();
    return [
      for (var i = 0; i < 8; i++)
        r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  // --- CRUD ---------------------------------------------------------------

  /// Deletes the file at [path] (a song's audio or cover) unless a song
  /// still uses it: an import may have the same file as a download. Call it
  /// once the song it was for is gone or has another.
  Future<void> deleteUnusedFile(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final db = await database;
      final stored = LibraryFiles.toStored(path);
      // NOCASE: on Windows it's the same file.
      final used = await db.rawQuery(
        'SELECT 1 FROM songs WHERE filePath = ?1 COLLATE NOCASE '
        'OR thumbnailUrl = ?1 COLLATE NOCASE LIMIT 1',
        [stored],
      );
      if (used.isNotEmpty) {
        logI('[Delete] another song uses $path: kept');
        return;
      }
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
        logI('[Delete] $path');
      }
    } catch (e) {
      logW('[Delete] could not delete $path: $e');
    }
  }

  Future<bool> existsByYoutubeId(String youtubeId) async {
    final db = await database;
    final res = await db.rawQuery(
      'SELECT 1 FROM songs WHERE youtubeId = ? LIMIT 1',
      [youtubeId],
    );
    return res.isNotEmpty;
  }

  Future<int> insertSong(Song song) async {
    final db = await database;
    return db.insert(
      'songs',
      _toMap(song),
      conflictAlgorithm: ConflictAlgorithm.abort, // enforce UNIQUE(youtubeId)
    );
  }

  /// Adds [song], or updates the one with its youtubeId; returns its id.
  Future<int> upsertSong(Song song) async {
    final db = await database;
    final map = _toMap(song);
    final inserted = await db.insert(
      'songs',
      map,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    if (inserted != 0) return inserted;
    await db.update(
      'songs',
      map,
      where: 'youtubeId = ?',
      whereArgs: [song.youtubeId],
    );
    final rows = await db.query(
      'songs',
      columns: ['id'],
      where: 'youtubeId = ?',
      whereArgs: [song.youtubeId],
      limit: 1,
    );
    return rows.first['id'] as int;
  }

  Future<List<Song>> getAllSongs() async {
    final db = await database;
    final rows = await db.query('songs', orderBy: 'id DESC');
    return rows.map(_song).toList();
  }

  Future<Song?> getByYoutubeId(String youtubeId) async {
    final db = await database;
    final rows = await db.query(
      'songs',
      where: 'youtubeId = ?',
      whereArgs: [youtubeId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _song(rows.first);
  }

  /// Updates only the user-editable metadata. Other columns (duration, lyrics
  /// cache…) are owned by other flows and must not be overwritten from a
  /// possibly stale in-memory [Song].
  Future<void> updateSongMeta(
    String youtubeId, {
    required String title,
    required String author,
  }) async {
    final db = await database;
    await db.update(
      'songs',
      {'title': title, 'author': author},
      where: 'youtubeId = ?',
      whereArgs: [youtubeId],
    );
  }

  /// Points the song with [youtubeId] at another audio file (a download
  /// brought up to its original format).
  Future<void> updateSongFile(String youtubeId, String filePath) async {
    final db = await database;
    await db.update(
      'songs',
      {'filePath': LibraryFiles.toStored(filePath)},
      where: 'youtubeId = ?',
      whereArgs: [youtubeId],
    );
  }

  /// Saves where the song's cover is.
  Future<void> updateSongCover(String youtubeId, String path) async {
    final db = await database;
    await db.update(
      'songs',
      {'thumbnailUrl': LibraryFiles.toStored(path)},
      where: 'youtubeId = ?',
      whereArgs: [youtubeId],
    );
  }

  static const _pathColumns = [
    ('songs', 'filePath'),
    ('songs', 'thumbnailUrl'),
    ('playlists', 'coverPath'),
    ('plays', 'thumbnail'),
  ];

  /// Every file the library uses: songs, covers and playlists' covers.
  Future<Set<String>> filePaths() async {
    final db = await database;
    return {
      for (final (table, column) in _pathColumns)
        for (final row in await db.query(
          table,
          columns: [column],
          distinct: true,
        ))
          if (LibraryFiles.toFull(row[column] as String?) case final path?)
            path,
    };
  }

  /// Makes the paths saved before [LibraryFiles] relative to the songs
  /// folder, all at once, with a copy of the database first ([backupFile]).
  /// Returns how many changed. Run again it finds nothing to do.
  Future<int> makePathsRelative() async {
    if (LibraryFiles.root == null) return 0;
    final db = await database;
    final changes = [
      for (final (table, column) in _pathColumns)
        for (final row in await db.query(
          table,
          columns: [column],
          distinct: true,
        ))
          if (row[column] case final String old)
            if (LibraryFiles.toStored(old) case final now? when now != old)
              (table, column, old, now),
    ];
    if (changes.isEmpty) return 0;

    // Everything in the main file, then a copy of it.
    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    final backup = join(dirname(db.path), backupFile);
    await File(db.path).copy('$backup.partial');
    await File('$backup.partial').rename(backup);

    await db.transaction((txn) async {
      for (final (table, column, old, now) in changes) {
        await txn.update(
          table,
          {column: now},
          where: '$column = ?',
          whereArgs: [old],
        );
      }
    });
    return changes.length;
  }

  /// The database as it was before [makePathsRelative].
  static const backupFile = 'songs_before_relative_paths.db';

  Future<void> deleteSong(int id) async {
    final db = await database;
    await db.delete('songs', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteByYoutubeId(String youtubeId) async {
    final db = await database;
    await db.delete('songs', where: 'youtubeId = ?', whereArgs: [youtubeId]);
  }

  Future<int> count() async {
    final db = await database;
    final res = await db.rawQuery('SELECT COUNT(*) AS c FROM songs');
    return (res.first['c'] as int?) ?? 0;
  }

  /// Migrates the legacy `songs` table (which included `backgroundUrl`) to the
  /// new schema that keeps a single artwork column (`thumbnailUrl`) and enforces
  /// `UNIQUE(youtubeId)` — while preserving existing rows.
  ///
  /// Runs in a single transaction:
  /// 1) Create `songs_new` with the final schema (no `backgroundUrl`, UNIQUE on `youtubeId`)
  /// 2) Copy data from `songs` into `songs_new`
  ///    - Collapse artwork via `COALESCE(thumbnailUrl, backgroundUrl)`
  ///    - **Deduplicate** by `youtubeId` keeping the most recent row (MAX(id))
  /// 3) Drop old `songs` and rename `songs_new` -> `songs`
  ///
  /// Idempotent: if the current schema is already up to date (no `backgroundUrl`),
  /// it returns immediately.
  Future<void> migrateToSingleThumbnailIfNeeded() async {
    final db = await database;

    Future<Set<String>> currentColumns() async {
      final res = await db.rawQuery('PRAGMA table_info(songs)');
      return res.map((r) => r['name'] as String).toSet();
    }

    final cols = await currentColumns();
    if (!cols.contains('backgroundUrl')) {
      // Already on the new schema.
      return;
    }

    await db.transaction((txn) async {
      // 1) Create new table with final schema (single thumbnail & UNIQUE youtubeId)
      await txn.execute('''
      CREATE TABLE IF NOT EXISTS songs_new (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        youtubeId TEXT NOT NULL UNIQUE,
        title TEXT NOT NULL,
        author TEXT NOT NULL,
        filePath TEXT NOT NULL,
        thumbnailUrl TEXT,
        CHECK (length(trim(youtubeId)) > 0),
        CHECK (length(trim(title)) > 0),
        CHECK (length(trim(author)) > 0),
        CHECK (length(trim(filePath)) > 0)
      )
    ''');

      await txn.execute(
        'CREATE INDEX IF NOT EXISTS idx_songs_title  ON songs_new(title)',
      );
      await txn.execute(
        'CREATE INDEX IF NOT EXISTS idx_songs_author ON songs_new(author)',
      );

      // 2) Copy data choosing exactly one row per youtubeId (latest by MAX(id))
      await txn.execute('''
      INSERT INTO songs_new (id, youtubeId, title, author, filePath, thumbnailUrl)
      SELECT  s.id,
              s.youtubeId,
              s.title,
              s.author,
              s.filePath,
              COALESCE(s.thumbnailUrl, s.backgroundUrl)
      FROM songs s
      JOIN (
        SELECT youtubeId, MAX(id) AS keep_id
        FROM songs
        GROUP BY youtubeId
      ) k ON k.youtubeId = s.youtubeId AND k.keep_id = s.id
    ''');

      // 3) Replace old table
      await txn.execute('DROP TABLE songs');
      await txn.execute('ALTER TABLE songs_new RENAME TO songs');
    });
  }

  // --- Playlist CRUD -------------------------------------------------------

  /// [createdAt] is now, unless it comes from a backup.
  Future<Playlist> createPlaylist(
    String name, {
    DateTime? createdAt,
    String? description,
  }) async {
    final db = await database;
    final pl = Playlist(
      name: name,
      createdAt: createdAt,
      description: description,
    );
    final id = await db.insert('playlists', {
      ...pl.toMap(includeId: false),
      'uid': newUid(),
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });
    return pl.copyWith(id: id);
  }

  Future<List<Playlist>> getAllPlaylists() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT p.*,
             (SELECT COUNT(*) FROM playlist_songs ps WHERE ps.playlistId = p.id) AS songCount
      FROM playlists p
      ORDER BY p.createdAt DESC
    ''');
    final art = await _playlistCoverArt(db);
    return rows.map((r) {
      final pl = _playlist(r);
      return pl.copyWith(coverArt: art[pl.id] ?? const []);
    }).toList();
  }

  /// Up to [Playlist.maxCoverArt] distinct artworks per playlist, in playlist
  /// order, skipping songs without artwork. One query for all playlists.
  Future<Map<int, List<String>>> _playlistCoverArt(DatabaseExecutor db) async {
    final rows = await db.rawQuery('''
      SELECT ps.playlistId AS playlistId, s.thumbnailUrl AS art
      FROM playlist_songs ps
      JOIN songs s ON s.id = ps.songId
      WHERE s.thumbnailUrl IS NOT NULL AND TRIM(s.thumbnailUrl) != ''
      ORDER BY ps.playlistId, ps.position, ps.id
    ''');
    final result = <int, List<String>>{};
    for (final r in rows) {
      final list = result.putIfAbsent(r['playlistId'] as int, () => []);
      final art = LibraryFiles.toFull(r['art'] as String)!;
      if (list.length < Playlist.maxCoverArt && !list.contains(art)) {
        list.add(art);
      }
    }
    return result;
  }

  /// Its name, description and picked cover (null: none).
  Future<void> updatePlaylistDetails(
    int id, {
    required String name,
    required String? description,
    required String? coverPath,
  }) async {
    final db = await database;
    final d = description?.trim();
    await db.update(
      'playlists',
      {
        'name': name.trim(),
        'description': d == null || d.isEmpty ? null : d,
        'coverPath': LibraryFiles.toStored(coverPath),
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deletePlaylist(int id) async {
    final db = await database;
    await db.delete('playlists', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> addSongToPlaylist(int playlistId, int songId) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS pos FROM playlist_songs WHERE playlistId = ?',
      [playlistId],
    );
    final pos = (rows.first['pos'] as int?) ?? 0;
    await db.insert('playlist_songs', {
      'playlistId': playlistId,
      'songId': songId,
      'position': pos,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  /// Adds the song to the playlist where [order] (YouTube ids) puts it:
  /// after the closest song before it there that the playlist has; if it has
  /// none, before the closest one after it; if neither, at the end. Does
  /// nothing if the playlist or the song is gone, or it's already in it.
  Future<void> placeInPlaylist(
    int playlistId,
    String youtubeId, {
    required List<String> order,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final song = await txn.query(
        'songs',
        columns: ['id'],
        where: 'youtubeId = ?',
        whereArgs: [youtubeId],
      );
      final playlist = await txn.query(
        'playlists',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [playlistId],
      );
      if (song.isEmpty || playlist.isEmpty) return;
      final rows = await txn.rawQuery(
        '''
        SELECT ps.id AS id, s.youtubeId AS youtubeId FROM playlist_songs ps
        JOIN songs s ON s.id = ps.songId
        WHERE ps.playlistId = ?
        ORDER BY ps.position, ps.id
        ''',
        [playlistId],
      );
      final current = [for (final r in rows) r['youtubeId'] as String];
      if (current.contains(youtubeId)) return;

      final at = order.indexOf(youtubeId);
      final before = order.take(at < 0 ? 0 : at).toList().reversed;
      final after = order.skip(at < 0 ? order.length : at + 1);
      final previous = before.where(current.contains).firstOrNull;
      final next = after.where(current.contains).firstOrNull;
      final index = previous != null
          ? current.indexOf(previous) + 1
          : next != null
          ? current.indexOf(next)
          : current.length;

      final batch = txn.batch();
      for (var i = 0; i < rows.length; i++) {
        batch.update(
          'playlist_songs',
          {'position': i < index ? i : i + 1},
          where: 'id = ?',
          whereArgs: [rows[i]['id']],
        );
      }
      batch.insert('playlist_songs', {
        'playlistId': playlistId,
        'songId': song.first['id'],
        'position': index,
      });
      await batch.commit(noResult: true);
    });
  }

  Future<void> removeSongFromPlaylist(int playlistId, int songId) async {
    final db = await database;
    await db.delete(
      'playlist_songs',
      where: 'playlistId = ? AND songId = ?',
      whereArgs: [playlistId, songId],
    );
  }

  /// Playlists that contain [songId], by name.
  Future<List<Playlist>> getPlaylistsContainingSong(int songId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT p.* FROM playlists p
      WHERE EXISTS (
        SELECT 1 FROM playlist_songs ps
        WHERE ps.playlistId = p.id AND ps.songId = ?
      )
      ORDER BY p.name COLLATE NOCASE
      ''',
      [songId],
    );
    return rows.map(_playlist).toList();
  }

  Future<List<Song>> getPlaylistSongs(int playlistId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT s.* FROM songs s
      JOIN playlist_songs ps ON ps.songId = s.id
      WHERE ps.playlistId = ?
      ORDER BY ps.position ASC
      ''',
      [playlistId],
    );
    return rows.map(_song).toList();
  }

  /// The songs in [playlistId] that are in no other playlist.
  Future<List<Song>> getSongsOnlyIn(int playlistId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT s.* FROM songs s
      JOIN playlist_songs ps ON ps.songId = s.id
      WHERE ps.playlistId = ? AND NOT EXISTS (
        SELECT 1 FROM playlist_songs o
        WHERE o.songId = s.id AND o.playlistId != ps.playlistId
      )
      ORDER BY ps.position ASC
      ''',
      [playlistId],
    );
    return rows.map(_song).toList();
  }

  /// Stores the duration decoded from the song's audio file. The file is the
  /// source of truth, so this overwrites any different stored value
  /// (e.g. missing or wrong metadata).
  Future<void> saveDuration(String youtubeId, Duration duration) async {
    final seconds = (duration.inMilliseconds / 1000).round();
    final db = await database;
    await db.update(
      'songs',
      {'duration': seconds},
      where: 'youtubeId = ? AND duration != ?',
      whereArgs: [youtubeId, seconds],
    );
  }

  Future<String?> getSyncedLyrics(String youtubeId) async {
    final db = await database;
    final rows = await db.query(
      'songs',
      columns: ['syncedLyrics'],
      where: 'youtubeId = ?',
      whereArgs: [youtubeId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['syncedLyrics'] as String?;
  }

  /// Every song's saved lyrics, by YouTube id.
  Future<Map<String, String>> getAllSyncedLyrics() async {
    final db = await database;
    final rows = await db.query(
      'songs',
      columns: ['youtubeId', 'syncedLyrics'],
      where: "syncedLyrics IS NOT NULL AND TRIM(syncedLyrics) != ''",
    );
    return {
      for (final r in rows)
        r['youtubeId'] as String: r['syncedLyrics'] as String,
    };
  }

  /// Saves the song's lyrics; the translation was of the ones before.
  Future<void> saveSyncedLyrics(
    String youtubeId,
    String lrc, {
    bool keepTranslation = false,
  }) async {
    final db = await database;
    await db.update(
      'songs',
      {'syncedLyrics': lrc, if (!keepTranslation) 'lyricsTranslation': null},
      where: 'youtubeId = ?',
      whereArgs: [youtubeId],
    );
  }

  Future<String?> getLyricsTranslation(String youtubeId) async {
    final db = await database;
    final rows = await db.query(
      'songs',
      columns: ['lyricsTranslation'],
      where: 'youtubeId = ?',
      whereArgs: [youtubeId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['lyricsTranslation'] as String?;
  }

  Future<void> saveLyricsTranslation(String youtubeId, String text) async {
    final db = await database;
    await db.update(
      'songs',
      {'lyricsTranslation': text},
      where: 'youtubeId = ?',
      whereArgs: [youtubeId],
    );
  }

  static Song _song(Map<String, Object?> row) => Song.fromMap({
    ...row,
    'filePath': LibraryFiles.toFull(row['filePath'] as String?),
    'thumbnailUrl': LibraryFiles.toFull(row['thumbnailUrl'] as String?),
  });

  static Playlist _playlist(Map<String, Object?> row) => Playlist.fromMap({
    ...row,
    'coverPath': LibraryFiles.toFull(row['coverPath'] as String?),
  });

  Map<String, Object?> _toMap(Song s) => {
    'youtubeId': s.youtubeId,
    'title': s.title,
    'author': s.author,
    'filePath': LibraryFiles.toStored(s.filePath),
    'thumbnailUrl': LibraryFiles.toStored(s.thumbnailUrl),
    'duration': s.duration,
  };
}

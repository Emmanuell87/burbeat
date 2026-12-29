// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/network/youtube_refusal.dart';
import 'package:burbeat/features/backup/data/library_backup.dart';
import 'package:burbeat/features/backup/state/library_backup_model.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/state/song_downloads.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A server that has every song but the [missing] ones; [online] false:
/// nothing answers. Downloaded songs go to the database, as the real ones.
class _FakeApi extends Fake implements DownloadService {
  bool online = true;

  /// YouTube gives none.
  bool blocked = false;
  final missing = <String>{};
  final asked = <String>[];

  /// Runs before each download answers.
  Future<void> Function(String id)? onDownload;

  @override
  Future<bool> checkHealth() async => online;

  @override
  Future<Song> download(
    String url, {
    void Function(double progress)? onProgress,
    DownloadCancel? cancel,
    bool replacing = false,
    String quality = 'high',
  }) async {
    final id = Uri.parse(url).queryParameters['v']!;
    asked.add(id);
    await onDownload?.call(id);
    if (cancel!.isCancelled) throw DownloadCancelledException();
    if (blocked) throw const YoutubeRefusedException(YoutubeRefusal.blocked);
    if (!online || missing.contains(id)) throw Exception('no');
    final song = Song(
      youtubeId: id,
      title: 'From YouTube',
      author: 'A channel',
      filePath: 'C:/none/$id.m4a',
    );
    await DatabaseService().upsertSong(song);
    return song;
  }
}

/// An id like YouTube's.
String yt(int n) => 'song${'$n'.padLeft(7, '0')}';

void main() {
  final db = DatabaseService();
  late _FakeApi api;
  late SettingsService settings;
  late LibraryModel library;
  late PlaylistsModel playlists;
  late LibraryBackupModel backup;

  LibraryBackupModel open() => LibraryBackupModel(
    settings: settings,
    library: library,
    playlists: playlists,
    downloads: SongDownloads(api, library),
    api: api,
  );

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_backup_unit_');
    await databaseFactory.setDatabasesPath(dir.path);
  });

  Future<void> wipe() async {
    final d = await db.database;
    for (final t in ['playlist_songs', 'playlists', 'songs']) {
      await d.delete(t);
    }
    await library.load();
    await playlists.load();
  }

  setUp(() async {
    api = _FakeApi();
    settings = SettingsService.inMemory();
    library = LibraryModel(settings);
    playlists = PlaylistsModel(settings);
    await wipe();
    backup = open();
  });

  Future<void> addSong(String id, {String? title}) => db.insertSong(
    Song(
      youtubeId: id,
      title: title ?? 'Title $id',
      author: 'Artist $id',
      filePath: 'C:/none/$id.m4a',
    ),
  );

  Future<int> addPlaylist(String name, List<String> ids) async {
    final p = await db.createPlaylist(name);
    for (final id in ids) {
      await db.addSongToPlaylist(p.id!, (await db.getByYoutubeId(id))!.id!);
    }
    return p.id!;
  }

  Future<List<String>> songsIn(String name) async {
    final p = (await db.getAllPlaylists()).singleWhere((p) => p.name == name);
    return [for (final s in await db.getPlaylistSongs(p.id!)) s.youtubeId];
  }

  final restored = restoredPlaylistName(DateTime.now());

  Future<void> finished() async {
    while (backup.isRunning) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// A library of 4 songs and a playlist (4, 2, 1), through its file.
  Future<LibraryBackup> sample() async {
    for (var i = 1; i <= 4; i++) {
      await addSong(yt(i));
    }
    await db.saveSyncedLyrics(yt(2), '[00:01.00]Hola, qué más');
    await addPlaylist('Mañana', [yt(4), yt(2), yt(1)]);
    final file = (await backup.snapshot()).encode(DateTime(2026));
    await wipe();
    return LibraryBackup.decode(file);
  }

  group('file', () {
    test('keeps songs, lyrics and playlists in order, and no paths', () async {
      for (var i = 1; i <= 3; i++) {
        await addSong(yt(i));
      }
      await db.saveSyncedLyrics(yt(2), '[00:01.00]Hola, qué más');
      await addPlaylist('Mañana', [yt(3), yt(1)]);
      final bytes = (await backup.snapshot()).encode(DateTime(2026));
      expect(utf8.decode(bytes), isNot(contains('C:/none')));

      final read = LibraryBackup.decode(bytes);
      expect([for (final s in read.songs) s.id], [yt(1), yt(2), yt(3)]);
      expect(read.songs[0].lyrics, isNull);
      expect(read.songs[1].lyrics, '[00:01.00]Hola, qué más');
      expect(read.playlists.single.name, 'Mañana');
      expect(read.playlists.single.songIds, [yt(3), yt(1)]);
    });

    test('keeps a playlist\'s description, not its cover', () async {
      await addSong(yt(1));
      final id = await addPlaylist('Mañana', [yt(1)]);
      await db.updatePlaylistDetails(
        id,
        name: 'Mañana',
        description: 'Para despertar',
        coverPath: 'C:/none/covers/x.jpg',
      );
      final bytes = (await backup.snapshot()).encode(DateTime(2026));
      expect(utf8.decode(bytes), isNot(contains('covers')));
      final read = LibraryBackup.decode(bytes);
      expect(read.playlists.single.description, 'Para despertar');

      await wipe();
      await backup.restore(read);
      await finished();
      final back = (await db.getAllPlaylists()).singleWhere(
        (p) => p.name == 'Mañana',
      );
      expect(back.description, 'Para despertar');
      expect(back.coverPath, isNull);
    });

    test('refuses other files and newer versions', () {
      Matcher says(String text) => throwsA(
        isA<BackupFormatException>().having(
          (e) => e.message,
          'message',
          contains(text),
        ),
      );
      for (final text in ['', 'hello', '[]', '{"songs":[]}']) {
        expect(
          () => LibraryBackup.decode(utf8.encode(text)),
          says("isn't a Burbeat backup"),
          reason: text,
        );
      }
      expect(
        () => LibraryBackup.decode([0xff, 0xd8, 0xff]), // a photo
        says("isn't a Burbeat backup"),
      );
      expect(
        () => LibraryBackup.decode(
          utf8.encode('{"kind":"burbeat-library","version":2}'),
        ),
        says('newer version'),
      );
    });

    test('reads the backups made before the app was called Burbeat', () {
      final read = LibraryBackup.decode(
        utf8.encode(
          '{"kind":"emma-music-library","version":1,'
          '"songs":[{"id":"${yt(1)}","title":"A","author":"B"}]}',
        ),
      );
      expect(read.songs.single.id, yt(1));
    });

    test('skips entries it cannot use', () {
      final read = LibraryBackup.decode(
        utf8.encode(
          jsonEncode({
            'kind': 'burbeat-library',
            'version': 1,
            'songs': [
              {'id': yt(1), 'title': 'A', 'author': ''},
              {'id': yt(1), 'title': 'Again', 'author': 'B'},
              {'id': '../x', 'title': 'Bad', 'author': 'B'},
              {'title': 'No id'},
              7,
            ],
            'playlists': [
              {
                'name': 'P',
                'createdAt': 'x',
                'songs': [yt(1), yt(1), yt(9), 3],
              },
              {'name': ' ', 'songs': <String>[]},
            ],
          }),
        ),
      );
      expect(read.songs.single.title, 'A');
      expect(read.songs.single.author, 'Unknown');
      expect(read.playlists.single.songIds, [yt(1)]);
    });
  });

  group('restore', () {
    test('an empty library gets everything back as it was', () async {
      final file = await sample();
      final plan = await backup.plan(file);
      expect(plan.songs, 4);
      expect(plan.alreadyHere, 0);
      expect(plan.toDownload, 4);
      expect(plan.fromFiles, 0);
      expect(plan.playlists, 1);
      expect(plan.merging, isEmpty);
      expect(plan.restoredInto, startsWith('Restored · '));
      await backup.restore(file);
      await finished();

      expect(api.asked, [for (var i = 1; i <= 4; i++) yt(i)]);
      // Same order (newest first) and its own titles, not YouTube's.
      expect(
        [for (final s in library.songs) s.title],
        [for (var i = 4; i >= 1; i--) 'Title ${yt(i)}'],
      );
      expect(library.songs.every((s) => s.id != null), isTrue);
      expect(await db.getSyncedLyrics(yt(2)), '[00:01.00]Hola, qué más');
      expect(await songsIn('Mañana'), [yt(4), yt(2), yt(1)]);
      expect(playlists.playlists.length, 2);
      expect(await songsIn(restored), [yt(1), yt(2), yt(3), yt(4)]);
      expect(backup.left, 0);
      expect(backup.failed, isEmpty);
      expect(settings.pendingRestore, isNull);
    });

    test('adds to what there is, without changing it', () async {
      final file = await sample();
      await addSong(yt(2), title: 'My title');
      await addSong(yt(8));
      await addPlaylist('Mañana', [yt(8), yt(2)]);
      expect((await backup.plan(file)).merging, ['Mañana']);
      await backup.restore(file);
      await finished();

      expect(api.asked, [yt(1), yt(3), yt(4)]);
      expect((await db.getByYoutubeId(yt(2)))!.title, 'My title');
      expect(await songsIn('Mañana'), [yt(8), yt(4), yt(2), yt(1)]);
      expect(await db.count(), 5);
      // Only what it downloaded, to tell it apart.
      expect(await songsIn(restored), [yt(1), yt(3), yt(4)]);

      // Again: nothing to do.
      api.asked.clear();
      expect((await backup.plan(file)).restoredInto, isNull);
      await backup.restore(file);
      await finished();
      expect(api.asked, isEmpty);
      expect(await songsIn('Mañana'), [yt(8), yt(4), yt(2), yt(1)]);
    });

    test('playlists with the same name stay apart', () async {
      await addSong(yt(1));
      await addSong(yt(2));
      await addPlaylist('Mix', [yt(1)]);
      await addPlaylist('Mix', [yt(2)]);
      final file = await backup.snapshot();
      await wipe();
      await backup.restore(file);
      await finished();
      final all = (await db.getAllPlaylists()).where((p) => p.name == 'Mix');
      expect(all.length, 2);
      expect(all.every((p) => p.songCount == 1), isTrue);
    });

    test('songs that fail are kept apart, and can be tried again', () async {
      final file = await sample();
      api.missing.add(yt(2));
      await backup.restore(file);
      await finished();
      expect(backup.left, 0);
      expect([for (final s in backup.failed) s.id], [yt(2)]);
      expect(await songsIn('Mañana'), [yt(4), yt(1)]);

      api.missing.clear();
      await backup.retry();
      await finished();
      expect(backup.failed, isEmpty);
      expect(await songsIn('Mañana'), [yt(4), yt(2), yt(1)]);
      expect(await songsIn(restored), [yt(1), yt(2), yt(3), yt(4)]);
    });

    test('nothing arrives, no playlist for it', () async {
      final file = await sample();
      api.missing.addAll([for (var i = 1; i <= 4; i++) yt(i)]);
      await backup.restore(file);
      await finished();
      expect([for (final p in await db.getAllPlaylists()) p.name], ['Mañana']);
    });

    test('songs from files are not asked for', () async {
      await addSong('lclabc1234');
      await addSong(yt(1));
      final file = await backup.snapshot();
      await wipe();
      expect((await backup.plan(file)).fromFiles, 1);
      await backup.restore(file);
      await finished();
      expect(api.asked, [yt(1)]);
      expect(backup.failed.single.isLocalImport, isTrue);
    });

    test('a server that goes away pauses it; reopening goes on', () async {
      final file = await sample();
      api.onDownload = (id) async => api.online = id != yt(3);
      await backup.restore(file);
      await finished();
      expect(backup.left, 2);
      expect(backup.failed, isEmpty); // the server's fault, not the songs'

      // The app closed and opened again, with the server back.
      backup.dispose();
      api
        ..online = true
        ..onDownload = null
        ..asked.clear();
      backup = open();
      expect(backup.left, 2);
      expect(backup.done, 2);
      await backup.resume();
      expect(api.asked, [yt(3), yt(4)]);
      expect(await songsIn('Mañana'), [yt(4), yt(2), yt(1)]);
      expect(await songsIn(restored), [yt(1), yt(2), yt(3), yt(4)]);
    });

    test('a block by YouTube pauses it: no song counts as failed', () async {
      final file = await sample();
      api.onDownload = (id) async => api.blocked = id == yt(3);
      await backup.restore(file);
      await finished();
      expect(backup.left, 2);
      expect(backup.failed, isEmpty);
      expect(backup.blocked, isTrue);
      expect(api.asked, [yt(1), yt(2), yt(3)]);

      api
        ..blocked = false
        ..onDownload = null;
      await backup.retry();
      await finished();
      expect(backup.left, 0);
      expect(backup.blocked, isFalse);
      expect(await songsIn('Mañana'), [yt(4), yt(2), yt(1)]);
    });

    test('stopping keeps what arrived and drops the rest', () async {
      final file = await sample();
      api.onDownload = (id) async {
        if (id == yt(2)) await backup.discard();
      };
      await backup.restore(file);
      await finished();
      expect(api.asked, [yt(1), yt(2)]);
      expect([for (final s in library.songs) s.youtubeId], [yt(1)]);
      expect(backup.left, 0);
      expect(settings.pendingRestore, isNull);
    });

    test('a playlist deleted meanwhile stays deleted', () async {
      final file = await sample();
      api.onDownload = (id) async {
        if (id != yt(2)) return;
        for (final p in await db.getAllPlaylists()) {
          await db.deletePlaylist(p.id!);
        }
      };
      await backup.restore(file);
      await finished();
      expect(await db.getAllPlaylists(), isEmpty);
      expect(await db.count(), 4);
    });
  });
}

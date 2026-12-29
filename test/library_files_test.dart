// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/library_files.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/metrics/data/play_log.dart';
import 'package:burbeat/features/sync/data/sync_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory dir;
  late String songs, cache;
  late DatabaseService db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('burbeat_paths_');
    songs = p.join(dir.path, 'Mi música', 'Burbeat');
    cache = p.join(dir.path, 'cache');
    db = DatabaseService.at(p.join(dir.path, 'songs.db'));
  });

  tearDown(() async {
    LibraryFiles.root = null;
    await (await db.database).close();
  });

  Song song(String id, {String? cover}) => Song(
    youtubeId: id,
    title: id,
    author: 'x',
    filePath: p.join(songs, '$id.opus'),
    thumbnailUrl: cover ?? p.join(songs, '$id.jpg'),
  );

  /// Songs in the folder, one with its cover in the cache, a streamed one
  /// and one with a web cover; a playlist's cover and a play.
  Future<int> fill() async {
    await db.insertSong(song('aaaaaaaaaaa'));
    await db.insertSong(
      song('bbbbbbbbbbb', cover: p.join(cache, 'bbbbbbbbbbb.jpg')),
    );
    await db.insertSong(
      Song.stream(
        youtubeId: 'ccccccccccc',
        title: 'c',
        author: 'x',
        thumbnailUrl: 'https://example.com/c.jpg',
      ),
    );
    final list = (await db.createPlaylist('List')).id!;
    await db.updatePlaylistDetails(
      list,
      name: 'List',
      description: null,
      coverPath: p.join(songs, 'covers', 'x.jpg'),
    );
    await db.addSongToPlaylist(
      list,
      (await db.getByYoutubeId('aaaaaaaaaaa'))!.id!,
    );
    await PlayLog(db: db).add(
      PlayRecord(
        youtubeId: 'aaaaaaaaaaa',
        title: 'a',
        author: 'x',
        thumbnail: p.join(songs, 'aaaaaaaaaaa.jpg'),
        startedAt: DateTime(2026),
        listened: const Duration(minutes: 1),
      ),
    );
    return list;
  }

  /// What the database really has.
  Future<Map<String, Object?>> stored() async {
    final d = await db.database;
    return {
      for (final r in await d.query('songs'))
        r['youtubeId'] as String: (r['filePath'], r['thumbnailUrl']),
      'playlist': (await d.query('playlists')).single['coverPath'],
      'play': (await d.query('plays')).single['thumbnail'],
    };
  }

  final relative = {
    'aaaaaaaaaaa': ('aaaaaaaaaaa.opus', 'aaaaaaaaaaa.jpg'),
    'playlist': 'covers/x.jpg',
    'play': 'aaaaaaaaaaa.jpg',
  };

  /// Everything the app reads, with whole paths in [folder].
  Future<void> expectWhole(int list, String folder) async {
    final a = (await db.getByYoutubeId('aaaaaaaaaaa'))!;
    expect(a.filePath, p.join(folder, 'aaaaaaaaaaa.opus'));
    expect(a.thumbnailUrl, p.join(folder, 'aaaaaaaaaaa.jpg'));
    expect((await db.getPlaylistSongs(list)).single.filePath, a.filePath);
    expect((await db.getSongsOnlyIn(list)).single.filePath, a.filePath);
    final pl = (await db.getAllPlaylists()).single;
    expect(pl.coverPath, p.join(folder, 'covers', 'x.jpg'));
    expect(pl.coverArt, [a.thumbnailUrl]);
    expect(
      (await db.getPlaylistsContainingSong(a.id!)).single.coverPath,
      pl.coverPath,
    );
    final play = (await PlayLog(db: db).recent()).single;
    expect(play.thumbnail, a.thumbnailUrl);
    // The PC's server is told where each file is.
    final files = (await SyncStore(db).snapshot()).files;
    expect(files['aaaaaaaaaaa'], a.filePath);
    expect(await db.filePaths(), containsAll([a.filePath, pl.coverPath]));

    final all = {for (final s in await db.getAllSongs()) s.youtubeId: s};
    expect(all['bbbbbbbbbbb']!.thumbnailUrl, p.join(cache, 'bbbbbbbbbbb.jpg'));
    expect(all['ccccccccccc']!.isStream, isTrue);
    expect(all['ccccccccccc']!.thumbnailUrl, 'https://example.com/c.jpg');
  }

  test('kept relative, read whole, and the folder can change', () async {
    LibraryFiles.root = songs;
    final list = await fill();
    expect(await stored(), containsPair('playlist', 'covers/x.jpg'));
    for (final e in relative.entries) {
      expect((await stored())[e.key], e.value);
    }
    await expectWhole(list, songs);

    final other = p.join(dir.path, 'D', 'Burbeat');
    LibraryFiles.root = other;
    await expectWhole(list, other);
  });

  test('a library from before is converted once, with a copy first', () async {
    final list = await fill(); // no root yet: whole paths, as before
    final before = await stored();
    expect(before['play'], p.join(songs, 'aaaaaaaaaaa.jpg'));

    LibraryFiles.root = songs;
    await expectWhole(list, songs); // whole ones still read well
    expect(await db.makePathsRelative(), greaterThan(0));
    for (final e in relative.entries) {
      expect((await stored())[e.key], e.value);
    }
    await expectWhole(list, songs);
    expect(await db.makePathsRelative(), 0);

    // The copy opens and is the library as it was.
    final copy = DatabaseService.at(
      p.join(dir.path, DatabaseService.backupFile),
    );
    final converted = db;
    db = copy;
    expect(await stored(), before);
    await (await copy.database).close();
    db = converted;
  });

  test('changing a song\'s file or cover keeps them relative', () async {
    LibraryFiles.root = songs;
    await fill();
    await db.updateSongFile('aaaaaaaaaaa', p.join(songs, 'a.low.opus'));
    await SyncStore(db).setCover('aaaaaaaaaaa', p.join(songs, 'new.jpg'));
    expect((await stored())['aaaaaaaaaaa'], ('a.low.opus', 'new.jpg'));
  });

  group('an import and a download of the same song', () {
    late LibraryModel library;

    setUp(() async {
      LibraryFiles.root = songs;
      await Directory(songs).create(recursive: true);
      library = LibraryModel(
        await SettingsService.open(await db.database),
        db: db,
      );
    });

    Future<Song> saved(Song song, String audio) async {
      await File(song.filePath).writeAsString(audio);
      if (song.thumbnailUrl != null) {
        await File(song.thumbnailUrl!).writeAsString('cover');
      }
      return song.copyWith(id: await db.insertSong(song));
    }

    Future<String> picked(String name, String audio) async {
      final f = File(p.join(dir.path, name));
      await f.writeAsString(audio);
      return f.path;
    }

    test('sharing one file from before: it goes with the last one', () async {
      final download = await saved(song('aaaaaaaaaaa'), 'audio');
      final import = await saved(
        Song(
          youtubeId: 'lclabc',
          title: 'a',
          author: 'x',
          // Windows doesn't mind the case.
          filePath: p.join(songs, 'AAAAAAAAAAA.opus'),
        ),
        'audio',
      );
      await library.deleteFromDisk(import);
      expect(await File(download.filePath).exists(), isTrue);
      expect(await db.getByYoutubeId('lclabc'), isNull);

      await library.deleteFromDisk(download);
      expect(await File(download.filePath).exists(), isFalse);
      expect(await File(download.thumbnailUrl!).exists(), isFalse);
    });

    test('getting a better file doesn\'t take the shared one', () async {
      final download = await saved(song('aaaaaaaaaaa'), 'audio');
      await saved(
        Song(
          youtubeId: 'lclabc',
          title: 'a',
          author: 'x',
          filePath: download.filePath,
        ),
        'audio',
      );
      await library.load();
      await library.replaceFile(
        'aaaaaaaaaaa',
        p.join(songs, 'aaaaaaaaaaa.low.opus'),
      );
      expect(await File(download.filePath).exists(), isTrue);
    });

    test('an import has its own file, whatever its name', () async {
      final service = DownloadService(database: db);
      final source = await picked('aaaaaaaaaaa.opus', 'one');
      final import = await service.saveLocalFile(source, 'One', '');
      expect(p.basename(import.filePath), '${import.youtubeId}.opus');
      expect(await File(source).readAsString(), 'one');
      expect(LibraryModel.downloadQualityOf(import), isNull);

      // The download that used to be saved over it; then it's deleted.
      final download = await saved(song('aaaaaaaaaaa'), 'two');
      expect(await File(import.filePath).readAsString(), 'one');
      await library.deleteFromDisk(import);
      expect(await File(import.filePath).exists(), isFalse);
      expect(await File(download.filePath).readAsString(), 'two');
    });

    test('the same audio isn\'t imported twice; the same name is', () async {
      final service = DownloadService(database: db);
      await service.saveLocalFile(await picked('a.mp3', 'one'), 'One', '');
      await expectLater(
        service.saveLocalFile(await picked('b.mp3', 'one'), 'Again', ''),
        throwsA(isA<DuplicateSongException>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await service.saveLocalFile(await picked('a.mp3', 'two'), 'Two', '');
      expect(await db.getAllSongs(), hasLength(2));
      expect(await Directory(songs).list().length, 2);
    });
  });

  test('a folder that only starts the same isn\'t inside', () {
    LibraryFiles.root = songs;
    final near = p.join('$songs 2', 'a.opus');
    expect(LibraryFiles.toStored(near), near);
    expect(LibraryFiles.toStored(null), isNull);
    expect(LibraryFiles.toFull(''), '');
  });
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/library_files.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/platform/known_folders.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/downloads/data/storage_paths.dart';
import 'package:burbeat/features/downloads/state/songs_folder.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/queue/data/queue_service.dart';
import 'package:burbeat/features/settings/widgets/songs_folder_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Can't save the new folder, as a full disk (or a power cut) would.
class _CutSettings extends Fake implements SettingsService {
  _CutSettings(this._real);

  final SettingsService _real;

  @override
  String? get songsFolder => _real.songsFolder;

  @override
  Future<void> setSongsFolder(String path) =>
      throw const FileSystemException('cut');
}

/// A move that goes as the test says.
class _FakeFolder extends ChangeNotifier implements SongsFolder {
  final asked = <String>[];
  final done = Completer<String?>();

  @override
  String path = r'C:\Music\Burbeat';

  @override
  String get usual => r'C:\Music\Burbeat';

  @override
  bool get isUsual => path == usual;

  @override
  double? progress;

  void at(double v) {
    progress = v;
    notifyListeners();
  }

  @override
  Future<String?> moveTo(String picked, {String? noteDir}) {
    asked.add(picked);
    return done.future.whenComplete(() => progress = null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory dir;
  late DatabaseService db;
  late SettingsService settings;
  late LibraryModel library;
  late PlaylistsModel playlists;
  late String old, music;

  Future<void> write(String path, String text) async {
    await File(path).create(recursive: true);
    await File(path).writeAsString(text);
  }

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('burbeat_songs_');
    old = p.join(dir.path, 'Downloads', 'EmmaMusic');
    music = p.join(dir.path, 'Música');
    await databaseFactory.setDatabasesPath(dir.path);
    db = DatabaseService();
    final d = await db.database;
    for (final t in ['playlist_songs', 'playlists', 'songs']) {
      await d.delete(t);
    }
    settings = SettingsService.inMemory();
    library = LibraryModel(settings, db: db);
    playlists = PlaylistsModel(settings, db: db);
  });

  tearDown(() => LibraryFiles.root = null);

  Future<void> prepare() => SongsFolder.prepare(
    settings,
    oldDir: old,
    musicDir: music,
    noteDir: dir.path,
  );

  Song song(String id) => Song(
    youtubeId: id,
    title: id,
    author: 'x',
    filePath: p.join(old, '$id.opus'),
    thumbnailUrl: p.join(old, '$id.jpg'),
  );

  /// Two songs, a streamed one, a playlist with its own cover, and a file
  /// the library doesn't know.
  Future<int> fill() async {
    for (final id in ['aaaaaaaaaaa', 'bbbbbbbbbbb']) {
      await write(p.join(old, '$id.opus'), 'audio $id');
      await write(p.join(old, '$id.jpg'), 'art $id');
      await db.insertSong(song(id));
    }
    await db.insertSong(
      Song.stream(youtubeId: 'ccccccccccc', title: 'c', author: 'x'),
    );
    final cover = p.join(old, 'covers', 'playlist_1.jpg');
    await write(cover, 'cover');
    await write(p.join(old, 'mine.txt'), 'mine');
    final list = (await db.createPlaylist('List')).id!;
    await db.updatePlaylistDetails(
      list,
      name: 'List',
      description: null,
      coverPath: cover,
    );
    await library.load();
    await prepare();
    return list;
  }

  SongsFolder folder({
    SettingsService? saved,
    Set<String?> Function()? inUse,
    int? Function()? free,
    void Function()? onMoved,
  }) => SongsFolder(
    settings: saved ?? settings,
    library: library,
    playlists: playlists,
    db: db,
    inUse: inUse,
    onMoved: onMoved,
    freeSpace: (_) async => free?.call(),
    musicDir: music,
  );

  group('at startup', () {
    test('a new installation uses the Music folder', () async {
      await prepare();
      expect(LibraryFiles.root, p.join(music, 'Burbeat'));
      expect(
        await File(p.join(dir.path, SongsFolder.noteFile)).readAsString(),
        p.join(music, 'Burbeat'),
      );
    });

    test('an empty old folder doesn\'t count', () async {
      await Directory(old).create(recursive: true);
      await prepare();
      expect(LibraryFiles.root, p.join(music, 'Burbeat'));
    });

    test('songs from before stay where they are', () async {
      await write(p.join(old, 'a.opus'), 'a');
      await prepare();
      expect(LibraryFiles.root, old);
    });

    test('once chosen it doesn\'t change by itself', () async {
      final away = p.join(dir.path, 'unplugged', 'Burbeat');
      await settings.setSongsFolder(away);
      await write(p.join(old, 'a.opus'), 'a');
      await prepare();
      expect(LibraryFiles.root, away);
    });
  }, skip: !Platform.isWindows);

  group('moving', () {
    test('takes everything and the library follows', () async {
      final list = await fill();
      final f = folder();
      final seen = <double>[];
      f.addListener(() {
        if (f.progress case final v?) seen.add(v);
      });
      expect(await f.moveTo(music, noteDir: dir.path), isNull);

      final to = p.join(music, 'Burbeat');
      expect(f.path, to);
      expect(settings.songsFolder, to);
      final a = library.find('aaaaaaaaaaa')!;
      expect(a.filePath, p.join(to, 'aaaaaaaaaaa.opus'));
      expect(await File(a.filePath).readAsString(), 'audio aaaaaaaaaaa');
      expect(await File(a.thumbnailUrl!).readAsString(), 'art aaaaaaaaaaa');
      expect(library.find('ccccccccccc')!.isStream, isTrue);
      expect(
        playlists.byId(list)!.coverPath,
        p.join(to, 'covers', 'playlist_1.jpg'),
      );
      expect(await File(p.join(to, 'mine.txt')).readAsString(), 'mine');
      expect(await Directory(old).exists(), isFalse);
      expect(settings.oldSongsFolders, isEmpty);
      expect(f.isUsual, isTrue);
      expect(seen.last, 1);
      expect(f.progress, isNull);
      expect(
        await File(p.join(dir.path, SongsFolder.noteFile)).readAsString(),
        to,
      );
    });

    test('cut short, the songs stay and trying again works', () async {
      await fill();
      final problem = await folder(saved: _CutSettings(settings)).moveTo(music);
      expect(problem, contains('still where they were'));
      expect(settings.songsFolder, old);
      for (final path in await db.filePaths()) {
        if (p.isAbsolute(path)) expect(await File(path).exists(), isTrue);
      }

      expect(await folder().moveTo(music, noteDir: dir.path), isNull);
      final to = Directory(p.join(music, 'Burbeat'));
      // The copies of the first try were used, not repeated.
      expect(await to.list(recursive: true).length, 7);
    });

    test('the song playing goes at the next start', () async {
      await fill();
      final playing = p.join(old, 'aaaaaaaaaaa.opus');
      await folder(inUse: () => {playing}).moveTo(music, noteDir: dir.path);
      expect(await File(playing).exists(), isTrue);
      expect(await File(p.join(old, 'bbbbbbbbbbb.opus')).exists(), isFalse);
      expect(settings.oldSongsFolders, [old]);

      await folder().cleanUp();
      expect(await Directory(old).exists(), isFalse);
      expect(settings.oldSongsFolders, isEmpty);
    });

    test('moved again meanwhile, what every move left goes', () async {
      await fill();
      final other = p.join(dir.path, 'Other');
      String? at;
      final f = folder(inUse: () => {at});
      at = p.join(old, 'aaaaaaaaaaa.opus');
      await f.moveTo(other, noteDir: dir.path);
      expect(f.isUsual, isFalse);
      at = p.join(other, 'Burbeat', 'bbbbbbbbbbb.opus');
      await f.moveTo(music, noteDir: dir.path);
      expect(settings.oldSongsFolders, [p.join(other, 'Burbeat')]);
      expect(await Directory(old).exists(), isFalse); // no longer playing
      expect(await File(at).exists(), isTrue);

      // Back to one with something left: it's the songs' folder again.
      at = p.join(music, 'Burbeat', 'aaaaaaaaaaa.opus');
      await f.moveTo(other, noteDir: dir.path);
      expect(settings.oldSongsFolders, [p.join(music, 'Burbeat')]);

      await folder().cleanUp();
      expect(settings.oldSongsFolders, isEmpty);
      expect(await Directory(p.join(music, 'Burbeat')).exists(), isFalse);
      for (final path in await db.filePaths()) {
        if (!p.isAbsolute(path)) continue;
        expect(p.isWithin(other, path), isTrue);
        expect(await File(path).exists(), isTrue);
      }
    });

    test('left on a drive that is away: it waits for it', () async {
      await fill();
      final drive = [
        for (var c = 'D'.codeUnitAt(0); c <= 'Z'.codeUnitAt(0); c++)
          '${String.fromCharCode(c)}:\\',
      ].firstWhere((d) => !Directory(d).existsSync());
      final gone = p.join(dir.path, 'gone'); // its drive is here: nothing left
      await settings.setOldSongsFolders(['${drive}Burbeat', gone]);
      await folder().cleanUp();
      expect(settings.oldSongsFolders, ['${drive}Burbeat']);
    });

    test('a song downloaded while they move goes too', () async {
      await fill();
      // The space is asked once the files are listed.
      final f = folder(
        free: () {
          File(p.join(old, 'ddddddddddd.opus')).writeAsStringSync('late');
          File(p.join(old, 'aaaaaaaaaaa.opus')).writeAsStringSync('better one');
          return null;
        },
      );
      await db.insertSong(song('ddddddddddd'));
      expect(await f.moveTo(music, noteDir: dir.path), isNull);
      for (final (id, text) in [
        ('ddddddddddd', 'late'),
        ('aaaaaaaaaaa', 'better one'),
      ]) {
        final now = library.find(id)!.filePath;
        expect(now, p.join(music, 'Burbeat', '$id.opus'));
        expect(await File(now).readAsString(), text);
      }
    });

    test('one that finishes after they moved stays where it was', () async {
      await fill();
      final late = song('ddddddddddd');
      final f = folder(
        onMoved: () => File(late.filePath).writeAsStringSync('late'),
      );
      await f.moveTo(music, noteDir: dir.path);
      await db.insertSong(late);
      await folder().cleanUp();
      final kept = (await db.getByYoutubeId('ddddddddddd'))!.filePath;
      expect(kept, late.filePath);
      expect(await File(kept).readAsString(), 'late');
    });

    test('other files with the same names are never touched', () async {
      await fill();
      final theirs = p.join(music, 'Burbeat', 'aaaaaaaaaaa.opus');
      await write(theirs, 'something else');
      expect(await folder().moveTo(music), contains('same names'));
      expect(await File(theirs).readAsString(), 'something else');
      expect(settings.songsFolder, old);
      expect(await File(p.join(old, 'aaaaaaaaaaa.opus')).exists(), isTrue);
    });

    test('not without space, inside itself or to the same place', () async {
      await fill();
      expect(await folder(free: () => 1000).moveTo(music), contains('space'));
      expect(await folder().moveTo(p.join(old, 'covers')), contains('outside'));
      expect(await folder().moveTo(old), contains('already'));
      expect(settings.songsFolder, old);
      expect(await File(p.join(old, 'aaaaaaaaaaa.opus')).exists(), isTrue);
    });
  }, skip: !Platform.isWindows);

  test('with its drive away the songs aren\'t moved', () async {
    await fill();
    await Directory(old).rename('$old.away');
    expect(await folder().moveTo(music), contains('Connect its drive'));
    expect(settings.songsFolder, old);
  }, skip: !Platform.isWindows);

  test('picking the app\'s own folder, by any of its names, doesn\'t nest', () {
    for (final own in [r'D:\Burbeat', r'D:\eMusic', r'D:\EmmaMusic']) {
      expect(SongsFolder.folderIn(own), own);
    }
    expect(SongsFolder.folderIn(r'D:\Songs'), r'D:\Songs\Burbeat');
  });

  test('Windows tells where Music is', () {
    expect(Directory(windowsMusicDir()).existsSync(), isTrue);
  }, skip: !Platform.isWindows);

  testWidgets('Settings: picks a folder, asks, and says it\'s done', (t) async {
    final fake = _FakeFolder();
    var measured = 0;
    await t.pumpWidget(
      ChangeNotifierProvider<SongsFolder?>.value(
        value: fake,
        child: MaterialApp(
          theme: AppTheme.theme,
          home: Scaffold(
            body: SongsFolderRow(
              pick: (_) async => r'D:\Songs',
              onMoved: () => measured++,
            ),
          ),
        ),
      ),
    );
    expect(find.text(r'C:\Music\Burbeat'), findsOneWidget);

    await t.tap(find.text('Change'));
    await t.pumpAndSettle();
    expect(find.textContaining(r'D:\Songs\Burbeat'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(fake.asked, isEmpty);

    await t.tap(find.text('Change'));
    await t.pumpAndSettle();
    await t.tap(find.text('Move'));
    await t.pump();
    fake.at(0.42);
    await t.pump();
    expect(find.text('42%'), findsOneWidget);
    expect(find.text('Moving…'), findsOneWidget);
    fake.done.complete(null);
    await t.pumpAndSettle();
    expect(fake.asked, [r'D:\Songs']);
    expect(find.text('Songs moved.'), findsOneWidget);
    expect(measured, 1);
  }, skip: !Platform.isWindows);

  testWidgets('Settings: elsewhere, Change offers the Music folder too', (
    t,
  ) async {
    final fake = _FakeFolder()..path = r'D:\Songs\Burbeat';
    await t.pumpWidget(
      ChangeNotifierProvider<SongsFolder?>.value(
        value: fake,
        child: MaterialApp(
          theme: AppTheme.theme,
          home: Scaffold(
            body: SongsFolderRow(pick: (_) async => fail('no need to pick')),
          ),
        ),
      ),
    );
    await t.tap(find.text('Change'));
    await t.pumpAndSettle();
    expect(find.text('Choose another folder…'), findsOneWidget);
    await t.tap(find.text('Use the Music folder'));
    await t.pumpAndSettle();
    expect(find.text('Move your songs?'), findsOneWidget);
    await t.tap(find.text('Move'));
    await t.pump();
    fake.done.complete(null);
    fake.path = fake.usual;
    await t.pumpAndSettle();
    expect(fake.asked, [r'C:\Music\Burbeat']);
  }, skip: !Platform.isWindows);

  test('with its drive away, downloads say so and go nowhere else', () async {
    // A file where the folder should be: it can't be created.
    await write(p.join(dir.path, 'x'), '');
    LibraryFiles.root = p.join(dir.path, 'x', 'Burbeat');
    await expectLater(
      StoragePaths.appDownloadsDir(),
      throwsA(isA<SongsFolderMissingException>()),
    );
  }, skip: !Platform.isWindows);

  test('the queue takes the songs from the library, keeping its place', () {
    final a = song('aaaaaaaaaaa'), b = song('bbbbbbbbbbb');
    final q = QueueService()
      ..setBaseQueue([a, b, a])
      ..next()
      ..playNext(a)
      ..playNext(a);
    final now = {
      for (final s in [a, b])
        s.youtubeId: s.copyWith(
          filePath: s.filePath.replaceFirst(old, music),
          thumbnailUrl: s.thumbnailUrl!.replaceFirst(old, music),
        ),
    };
    q.refreshSongs((id) => now[id]);
    expect(q.current!.filePath, p.join(music, 'bbbbbbbbbbb.opus'));
    expect(q.current!.thumbnailUrl, p.join(music, 'bbbbbbbbbbb.jpg'));
    expect(q.baseIndex, 1);
    expect(identical(q.current, q.baseActive[1]), isTrue);
    expect(q.upNext.first.filePath, startsWith(music));
    expect(identical(q.upNext[0], q.upNext[1]), isFalse);
    expect(q.previous()!.filePath, p.join(music, 'aaaaaaaaaaa.opus'));
  });
}

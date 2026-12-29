// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Deleting a playlist with its songs: only if ticked, and only the songs no
// other playlist has. And several songs deleted at once with one of them
// playing: the player goes to one that stays and the files go (with the real
// player, media_kit / libmpv).

import 'dart:io';

import 'package:burbeat/app/navigation/app_navigator.dart';
import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/playlist.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/playlists/widgets/playlist_dialogs.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/media_env.dart';

class _Player extends ChangeNotifier implements PlayerStateModel {
  @override
  String? get currentFile => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Queue extends ChangeNotifier implements QueueStateModel {
  final removed = <String>[];

  @override
  void removeSongs(List<Song> songs) =>
      removed.addAll([for (final s in songs) s.youtubeId]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory dir;
  late DatabaseService db;
  late SettingsService settings;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('burbeat_delete_playlist_');
    await databaseFactory.setDatabasesPath(dir.path);
    db = DatabaseService();
    settings = await SettingsService.open(await db.database);
  });

  var nextSong = 0;
  Future<Song> addSong() async {
    final id = 'song_${(nextSong++).toString().padLeft(6, '0')}';
    final file = File(p.join(dir.path, '$id.m4a'))..writeAsStringSync('audio');
    await db.insertSong(
      Song(youtubeId: id, title: id, author: 'test', filePath: file.path),
    );
    return (await db.getByYoutubeId(id))!;
  }

  group('the dialog', () {
    late LibraryModel library;
    late PlaylistsModel playlists;
    late _Queue queue;
    late Playlist album;
    late List<Song> songs; // the album's; the last one is in another too

    Future<void> show(WidgetTester tester) async {
      await tester.runAsync(() async {
        library = LibraryModel(settings, db: db);
        playlists = PlaylistsModel(settings, db: db);
        await playlists.load();
        final a = await playlists.create('Old mix');
        final other = await playlists.create('Mix');
        songs = [await addSong(), await addSong(), await addSong()];
        for (final s in songs) {
          await playlists.addSong(a.id!, s.id!);
        }
        await playlists.addSong(other.id!, songs.last.id!);
        await library.load();
        album = playlists.byId(a.id!)!;
      });
      queue = _Queue();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlayerStateModel>.value(value: _Player()),
            ChangeNotifierProvider<QueueStateModel>.value(value: queue),
            ChangeNotifierProvider.value(value: library),
            ChangeNotifierProvider.value(value: playlists),
            ChangeNotifierProvider(create: (_) => AppNavigator()),
          ],
          child: MaterialApp(
            theme: AppTheme.theme,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => deletePlaylistWithConfirm(context, album),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await tester.tap(find.text('open'));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
    }

    Future<void> press(WidgetTester tester, String label) async {
      await tester.runAsync(() async {
        await tester.tap(find.text(label));
      });
      // Its steps go on between frames (files, the database, the lists).
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();
      }
    }

    bool has(Song s) => library.songs.any((x) => x.id == s.id);

    testWidgets('unticked: only the playlist goes', (tester) async {
      await show(tester);
      expect(find.text('Also delete its 2 songs'), findsOneWidget);
      expect(find.text('1 is in other playlists and stays.'), findsOneWidget);
      await press(tester, 'Delete');
      expect(playlists.byId(album.id!), isNull);
      expect(songs.every(has), isTrue);
      expect(songs.every((s) => File(s.filePath).existsSync()), isTrue);
      expect(queue.removed, isEmpty);
    });

    testWidgets('ticked: its songs go too, not the shared one', (tester) async {
      await show(tester);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await press(tester, 'Delete');
      expect(playlists.byId(album.id!), isNull);
      expect([for (final s in songs) has(s)], [false, false, true]);
      expect(
        [for (final s in songs) File(s.filePath).existsSync()],
        [false, false, true],
      );
      expect(queue.removed, [songs[0].youtubeId, songs[1].youtubeId]);
      final left = await tester.runAsync(db.getAllSongs);
      expect(left!.any((s) => s.id == songs[0].id), isFalse);
      expect(left.any((s) => s.id == songs[2].id), isTrue);
    });

    testWidgets('ticked and cancelled: nothing goes', (tester) async {
      await show(tester);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await press(tester, 'Cancel');
      expect(playlists.byId(album.id!), isNotNull);
      expect(songs.every(has), isTrue);
    });
  });

  final skip = MediaEnv.skipReason;
  test('several at once, one of them playing: on to one that stays, and the '
      'files go', () async {
    final env = await MediaEnv.create({
      'gone_a': 20,
      'gone_b': 20,
      'stays_c': 20,
    });
    final player = PlayerStateModel();
    final queue = QueueStateModel(player);
    player.attachQueue(queue);
    addTearDown(() async {
      player.dispose();
      await env.dispose();
    });
    final songs = <Song>[];
    for (final MapEntry(key: id, value: f) in env.files.entries) {
      await db.insertSong(
        Song(
          youtubeId: id,
          title: id,
          author: 'test',
          filePath: f.path,
          duration: 20,
        ),
      );
      songs.add((await db.getByYoutubeId(id))!);
    }
    final opened = <String>{};
    player.addListener(() => opened.add(player.id ?? ''));
    queue.setBaseQueue(songs);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(player.id, 'gone_a');

    queue.removeSongs(songs.sublist(0, 2));
    final library = LibraryModel(settings, db: db);
    for (final s in songs.sublist(0, 2)) {
      await library.deleteFromDisk(s);
    }
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(player.id, 'stays_c');
    expect(player.isPlaying, isTrue);
    expect(opened, isNot(contains('gone_b')));
    expect(
      [for (final s in songs) File(s.filePath).existsSync()],
      [false, false, true],
    );
  }, skip: skip);
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late DatabaseService db;
  late SettingsService settings;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_library_unit_');
    await databaseFactory.setDatabasesPath(dir.path);
    db = DatabaseService();
    settings = await SettingsService.open(await db.database);
  });

  Song song(String id, String title, String author) => Song(
    youtubeId: id,
    title: title,
    author: author,
    filePath: 'C:/music/$id.m4a',
  );

  /// A library holding [songs], given newest first.
  LibraryModel libraryWith(List<Song> songs) {
    final library = LibraryModel(settings, db: db);
    for (final s in songs.reversed) {
      library.add(s);
    }
    return library;
  }

  final cancion = song('song_0001', 'Canción', 'Zoe');
  final abril = song('song_0002', 'Abril', 'Árbol');
  final bruma = song('song_0003', 'Bruma', 'Mora');

  test('newest first by default', () {
    final library = libraryWith([bruma, abril, cancion]);
    expect(library.sort, LibrarySort.dateAdded);
    expect(library.ascending, isFalse);
    expect(library.visibleSongs, [bruma, abril, cancion]);
  });

  test('sorts by title or artist, ignoring accents, both ways', () {
    final library = libraryWith([bruma, abril, cancion]);
    library.setSort(LibrarySort.title, ascending: true);
    expect(library.visibleSongs, [abril, bruma, cancion]);
    library.setSort(LibrarySort.artist, ascending: false);
    expect(library.visibleSongs, [cancion, bruma, abril]);
  });

  test('the general search finds its songs by title and artist, the closest '
      'first, whatever the filter', () {
    final live = song('song_0004', 'Una canción en vivo', 'Mora');
    final by = song('song_0005', 'Lluvia', 'La Cancion Rota');
    final inside = song('song_0006', 'Recanción', 'Nadie');
    final library = libraryWith([by, inside, live, cancion, abril])
      ..setFilter('abril');
    expect(library.matching('CANCION'), [cancion, live, inside, by]);
    // Words of both, in any order.
    expect(library.matching('mora vivo'), [live]);
    // The filter finds the same ones.
    library.setFilter('mora vivo');
    expect(library.visibleSongs, [live]);
    library.setFilter('cancion ');
    expect(library.visibleSongs, hasLength(4));
    expect(library.matching('canción xyz'), isEmpty);
    expect(library.matching('  '), isEmpty);
    expect(library.orderedSongs, hasLength(5));
  });

  test('the sort is saved; a new library starts with it', () async {
    await libraryWith([]).setSort(LibrarySort.title, ascending: true);
    final again = LibraryModel(settings, db: db);
    expect(again.sort, LibrarySort.title);
    expect(again.ascending, isTrue);
    await again.setSort(LibrarySort.dateAdded, ascending: false);
  });

  test('the filter matches title or artist, without accents', () {
    final library = libraryWith([bruma, abril, cancion]);
    library.setFilter('cancion');
    expect(library.visibleSongs, [cancion]);
    library.setFilter('ARBOL');
    expect(library.visibleSongs, [abril]);
    library.setFilter('');
    expect(library.visibleSongs, hasLength(3));
  });

  test('notifies on changes, not when the filter stays the same', () {
    final library = libraryWith([abril]);
    var notified = 0;
    library.addListener(() => notified++);
    library.setFilter('a');
    library.setFilter('a');
    library.add(bruma);
    library.remove(abril);
    expect(notified, 3);
    expect(library.songs, [bruma]);
  });

  test('remove matches by database id, or YouTube id without one', () {
    final saved = Song(
      id: 7,
      youtubeId: 'song_0007',
      title: 'T',
      author: 'A',
      filePath: 'C:/music/7.m4a',
    );
    final library = libraryWith([saved, abril]);
    library.remove(song('song_0007', 'T', 'A')); // no id: by YouTube id
    expect(library.songs, [abril]);
  });

  test('updateMeta saves to the database and updates the list', () async {
    await db.insertSong(song('song_0099', 'Old', 'Someone'));
    final library = LibraryModel(settings, db: db);
    await library.load();
    await library.updateMeta('song_0099', title: 'New', author: 'Else');
    expect(library.songs.first.title, 'New');
    expect((await db.getByYoutubeId('song_0099'))!.author, 'Else');
  });

  test('a streamed song is kept without its file, its cover a moment '
      'later', () async {
    final library = LibraryModel(settings, db: db);
    final heard = Song.stream(
      youtubeId: 'heardheard1',
      title: 'Heard',
      author: 'Band',
      thumbnailUrl: 'C:/cache/stream_covers/heardheard1.hq.jpg',
      duration: 200,
    );
    final cover = Completer<String?>();
    final adding = library.addStreamed(heard, cover: (_) => cover.future);
    while (!library.has('heardheard1')) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    // There at once; not with the cover that gets trimmed.
    expect(library.find('heardheard1')!.thumbnailUrl, isNull);
    cover.complete('C:/library_covers/heardheard1.jpg');
    expect(await adding, isTrue);

    await library.load(); // as after a restart
    final kept = library.find('heardheard1')!;
    expect(kept.isStream, isTrue);
    expect(kept.duration, 200);
    expect(kept.thumbnailUrl, 'C:/library_covers/heardheard1.jpg');

    expect(await library.addStreamed(heard), isFalse);
    expect(library.songs.where((s) => s.title == 'Heard'), hasLength(1));

    // Downloaded later: the same song, now with its file.
    await library.replaceFile('heardheard1', 'C:/music/heardheard1.opus');
    await library.load();
    expect(library.find('heardheard1')!.isStream, isFalse);
    expect(library.find('heardheard1')!.id, kept.id);
    await library.deleteFromDisk(kept);
  });
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/playlists/data/playlist_covers.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Covers without files: "saving" names a copy, deleting notes it.
class FakeCovers extends PlaylistCovers {
  FakeCovers();

  var _n = 0;
  final deleted = <String>[];

  @override
  Future<String> save(int playlistId, String source) async =>
      'covers/playlist_${playlistId}_${_n++}.jpg';

  @override
  Future<void> delete(String? path) async {
    if (path != null) deleted.add(path);
  }
}

void main() {
  late DatabaseService db;
  late SettingsService settings;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp(
      'burbeat_playlists_unit_',
    );
    await databaseFactory.setDatabasesPath(dir.path);
    db = DatabaseService();
    settings = await SettingsService.open(await db.database);
  });

  var nextSong = 0;
  Future<Song> insertSong() async {
    final id = 'song_${(nextSong++).toString().padLeft(4, '0')}';
    await db.insertSong(
      Song(
        youtubeId: id,
        title: 'Title $id',
        author: 'Author',
        filePath: 'C:/music/$id.m4a',
      ),
    );
    return (await db.getByYoutubeId(id))!;
  }

  /// A fresh model over the shared database, with every playlist removed.
  Future<PlaylistsModel> emptyModel() async {
    final model = PlaylistsModel(settings, db: db);
    await model.load();
    for (final p in List.of(model.playlists)) {
      await model.delete(p.id!);
    }
    return model;
  }

  test('create and delete keep the list in step with the database', () async {
    final model = await emptyModel();
    final rock = await model.create('Rock');
    expect(model.playlists.map((p) => p.name), ['Rock']);
    await model.delete(rock.id!);
    expect(model.playlists, isEmpty);
    expect(await db.getAllPlaylists(), isEmpty);
  });

  test('filter ignores accents; sort by name or song count', () async {
    final model = await emptyModel();
    final cafe = await model.create('Café');
    await model.create('Bajo');
    await model.create('Andén');
    await model.addSong(cafe.id!, (await insertSong()).id!);

    model.setFilter('cafe');
    expect(model.visiblePlaylists.map((p) => p.name), ['Café']);
    model.setFilter('');

    await model.setSort(PlaylistSort.name, ascending: true);
    expect(model.visiblePlaylists.map((p) => p.name), [
      'Andén',
      'Bajo',
      'Café',
    ]);
    await model.setSort(PlaylistSort.songCount, ascending: false);
    expect(model.visiblePlaylists.first.name, 'Café');
    await model.setSort(PlaylistSort.dateCreated, ascending: false);
  });

  test('the sort is saved; a new model starts with it', () async {
    final model = await emptyModel();
    await model.setSort(PlaylistSort.name, ascending: true);
    final again = PlaylistsModel(settings, db: db);
    expect(again.sort, PlaylistSort.name);
    expect(again.ascending, isTrue);
    await again.setSort(PlaylistSort.dateCreated, ascending: false);
  });

  test('adding a song refreshes the count', () async {
    final model = await emptyModel();
    final mix = await model.create('Mix');
    await model.addSong(mix.id!, (await insertSong()).id!);
    expect(model.byId(mix.id!)!.songCount, 1);
  });

  test('removing a song from the open playlist updates its list', () async {
    final model = await emptyModel();
    final mix = await model.create('Mix');
    final a = await insertSong();
    final b = await insertSong();
    await model.addSong(mix.id!, a.id!);
    await model.addSong(mix.id!, b.id!);
    model.setOpen(model.byId(mix.id!), await model.readSongs(mix.id!));
    expect(model.openSongs, hasLength(2));

    await model.removeSong(mix.id!, a.id!);
    expect(model.openSongs.map((s) => s.id), [b.id]);
    expect(model.byId(mix.id!)!.songCount, 1);
  });

  test('a deleted or renamed song updates the open list', () async {
    final model = await emptyModel();
    final mix = await model.create('Mix');
    final a = await insertSong();
    final b = await insertSong();
    await model.addSong(mix.id!, a.id!);
    await model.addSong(mix.id!, b.id!);
    model.setOpen(model.byId(mix.id!), await model.readSongs(mix.id!));

    model.updateSongMeta(b.youtubeId, title: 'New', author: 'Else');
    expect(model.openSongs.firstWhere((s) => s.id == b.id).title, 'New');
    model.dropSong(a);
    expect(model.openSongs.map((s) => s.id), [b.id]);
  });

  test('closing with nothing open does not notify', () async {
    final model = await emptyModel();
    var notified = 0;
    model.addListener(() => notified++);
    model.setOpen(null, const []);
    expect(notified, 0);
  });

  group('details', () {
    late FakeCovers covers;
    late PlaylistsModel model;

    setUp(() async {
      await emptyModel();
      covers = FakeCovers();
      model = PlaylistsModel(settings, db: db, covers: covers);
      await model.load();
    });

    test('name and description are saved, the cover stays', () async {
      final p = await model.create('Rock');
      model.setOpen(model.byId(p.id!), const []);
      await model.editDetails(
        p.id!,
        name: '  Rock 90s ',
        description: '  Para el carro ',
      );
      expect(model.byId(p.id!)!.name, 'Rock 90s');
      expect(model.byId(p.id!)!.description, 'Para el carro');
      expect(model.open!.name, 'Rock 90s');

      await model.load(); // as the database has it
      expect(model.byId(p.id!)!.description, 'Para el carro');
      expect(model.byId(p.id!)!.coverPath, isNull);

      await model.editDetails(p.id!, name: 'Rock 90s', description: ' ');
      expect(model.byId(p.id!)!.description, isNull);
    });

    test('a picked cover replaces the old one; songs\' covers again', () async {
      final p = await model.create('Mix');
      await model.editDetails(
        p.id!,
        name: 'Mix',
        description: null,
        newCover: 'C:/pics/a.png',
      );
      final first = model.byId(p.id!)!.coverPath!;
      expect(model.byId(p.id!)!.coverImages, [first]);

      await model.editDetails(
        p.id!,
        name: 'Mix',
        description: null,
        newCover: 'C:/pics/b.png',
      );
      final second = model.byId(p.id!)!.coverPath!;
      expect(second, isNot(first));
      expect(covers.deleted, [first]);

      // Only the name changes: the cover stays.
      await model.editDetails(p.id!, name: 'Mix 2', description: null);
      expect(model.byId(p.id!)!.coverPath, second);

      await model.editDetails(
        p.id!,
        name: 'Mix 2',
        description: null,
        songCovers: true,
      );
      expect(model.byId(p.id!)!.coverPath, isNull);
      expect(covers.deleted, [first, second]);
      await model.load();
      expect(model.byId(p.id!)!.coverPath, isNull);
    });

    test('deleting a playlist deletes its cover', () async {
      final p = await model.create('Mix');
      await model.editDetails(
        p.id!,
        name: 'Mix',
        description: null,
        newCover: 'C:/pics/a.png',
      );
      final cover = model.byId(p.id!)!.coverPath!;
      await model.delete(p.id!);
      expect(covers.deleted, [cover]);
    });
  });
}

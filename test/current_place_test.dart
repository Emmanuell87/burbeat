// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/app/navigation/app_navigator.dart';
import 'package:burbeat/app/navigation/current_place.dart';
import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late DatabaseService db;
  late SettingsService settings;
  late PlaylistsModel playlists;
  late AppNavigator nav;
  late CurrentPlace place;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_place_unit_');
    await databaseFactory.setDatabasesPath(dir.path);
    db = DatabaseService();
    settings = await SettingsService.open(await db.database);
  });

  setUp(() async {
    playlists = PlaylistsModel(settings, db: db);
    await playlists.load();
    nav = AppNavigator();
    place = CurrentPlace(nav, playlists);
  });

  tearDown(() => place.dispose());

  /// Lets the playlist's songs be read.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  var nextSong = 0;
  Future<int> playlistWithASong(String name) async {
    final pl = await playlists.create(name);
    final id = 'song_${(nextSong++).toString().padLeft(4, '0')}';
    await db.insertSong(
      Song(youtubeId: id, title: id, author: 'A', filePath: 'C:/m/$id.m4a'),
    );
    await playlists.addSong(pl.id!, (await db.getByYoutubeId(id))!.id!);
    return pl.id!;
  }

  test('a section shows at once', () {
    var notified = 0;
    place.addListener(() => notified++);
    nav.goTo(AppRoute.home);
    expect(place.route, AppRoute.home);
    expect(notified, 1);
  });

  test(
    'a playlist shows once its songs are read, and is the open one',
    () async {
      final id = await playlistWithASong('Mix');
      nav.go(NavEntry(AppRoute.playlists, playlistId: id));
      expect(place.route, AppRoute.library); // still reading
      await settle();
      expect(place.route, AppRoute.playlists);
      expect(playlists.open?.id, id);
      expect(playlists.openSongs, hasLength(1));

      nav.back();
      expect(place.route, AppRoute.library);
      expect(playlists.open, isNull);
    },
  );

  test('a playlist overtaken by another navigation never shows', () async {
    final id = await playlistWithASong('Slow');
    nav.go(NavEntry(AppRoute.playlists, playlistId: id));
    nav.goTo(AppRoute.home);
    await settle();
    expect(place.route, AppRoute.home);
    expect(playlists.open, isNull);
  });

  test('a deleted playlist is dropped from the history', () async {
    final id = await playlistWithASong('Gone');
    nav.goTo(AppRoute.playlists);
    nav.go(NavEntry(AppRoute.playlists, playlistId: id));
    await settle();
    nav.goTo(AppRoute.home);
    await playlists.delete(id);

    nav.back(); // to the deleted playlist
    await settle();
    expect(place.route, AppRoute.playlists);
    expect(place.entry.playlistId, isNull);
    expect(playlists.open, isNull);
  });

  test('search results show on the visit once they arrive', () {
    final entry = NavEntry(AppRoute.search, searchQuery: 'x');
    nav.go(entry);
    expect(place.entry, same(entry));
    expect(place.entry.searchResults, isNull);
    entry.searchResults = const [];
    expect(place.entry.searchResults, isEmpty);
  });
}

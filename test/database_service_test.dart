// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/models/playlist.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/database/database.service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late DatabaseService db;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_db_unit_');
    await databaseFactory.setDatabasesPath(dir.path);
    db = DatabaseService();
  });

  Future<Song> insert(String id, {int duration = 0}) async {
    await db.insertSong(
      Song(
        youtubeId: id,
        title: 'Title $id',
        author: 'Author',
        filePath: 'C:/music/$id.m4a',
        duration: duration,
      ),
    );
    return (await db.getByYoutubeId(id))!;
  }

  group('upsertSong', () {
    Song song(String title) => Song(
      youtubeId: 'upsert_id',
      title: title,
      author: 'Author',
      filePath: 'C:/music/upsert_id.m4a',
    );

    test('gives the id, new or updated (a playlist needs it)', () async {
      final id = await db.upsertSong(song('First'));
      expect(id, (await db.getByYoutubeId('upsert_id'))!.id);
      expect(await db.upsertSong(song('Again')), id);
      expect((await db.getByYoutubeId('upsert_id'))!.title, 'Again');
    });
  });

  group('saveDuration', () {
    test('fills a missing length', () async {
      await insert('missing');
      await db.saveDuration('missing', const Duration(seconds: 239));
      expect((await db.getByYoutubeId('missing'))!.duration, 239);
    });

    test('overwrites a wrong stored length (the file is the truth)', () async {
      await insert('wrong_id', duration: 183);
      await db.saveDuration('wrong_id', const Duration(seconds: 231));
      expect((await db.getByYoutubeId('wrong_id'))!.duration, 231);
    });

    test('rounds to the nearest second', () async {
      await insert('round_id', duration: 0);
      await db.saveDuration('round_id', const Duration(milliseconds: 230600));
      expect((await db.getByYoutubeId('round_id'))!.duration, 231);
      await db.saveDuration('round_id', const Duration(milliseconds: 230400));
      expect((await db.getByYoutubeId('round_id'))!.duration, 230);
    });

    test('does not touch other songs', () async {
      await insert('target', duration: 10);
      await insert('other_id', duration: 99);
      await db.saveDuration('target', const Duration(seconds: 20));
      expect((await db.getByYoutubeId('other_id'))!.duration, 99);
    });
  });

  group('playlist cover art', () {
    Future<Song> song(String id, String? art) async {
      await db.insertSong(
        Song(
          youtubeId: id,
          title: 'T $id',
          author: 'A',
          filePath: 'C:/music/$id.m4a',
          thumbnailUrl: art,
        ),
      );
      return (await db.getByYoutubeId(id))!;
    }

    Future<Playlist> playlistWith(String name, List<Song> songs) async {
      final pl = await db.createPlaylist(name);
      for (final s in songs) {
        await db.addSongToPlaylist(pl.id!, s.id!);
      }
      return pl;
    }

    List<String> coverOf(List<Playlist> all, Playlist pl) =>
        all.firstWhere((p) => p.id == pl.id).coverArt;

    test(
      'up to 4 distinct artworks, in playlist order, skipping none',
      () async {
        final s = [
          await song('cov_s1', 'C:/art/1.jpg'),
          await song('cov_s2', null), // no artwork
          await song('cov_s3', 'C:/art/3.jpg'),
          await song('cov_s4', 'C:/art/1.jpg'), // duplicate artwork
          await song('cov_s5', 'https://img/5.jpg'),
          await song('cov_s6', 'C:/art/6.jpg'),
          await song('cov_s7', 'C:/art/7.jpg'),
        ];
        final pl = await playlistWith('Mosaic', s);

        final all = await db.getAllPlaylists();
        expect(coverOf(all, pl), [
          'C:/art/1.jpg',
          'C:/art/3.jpg',
          'https://img/5.jpg',
          'C:/art/6.jpg',
        ]);
      },
    );

    test(
      'empty playlist and playlists without artwork have no cover art',
      () async {
        final empty = await playlistWith('Empty', []);
        final noArt = await playlistWith('No art', [
          await song('cov_n1', null),
          await song('cov_n2', '  '),
        ]);

        final all = await db.getAllPlaylists();
        expect(coverOf(all, empty), isEmpty);
        expect(coverOf(all, noArt), isEmpty);
      },
    );

    test('deleting a song removes its artwork from the cover', () async {
      final a = await song('cov_d1', 'C:/art/d1.jpg');
      final b = await song('cov_d2', 'C:/art/d2.jpg');
      final pl = await playlistWith('Delete', [a, b]);

      await db.deleteSong(a.id!);

      expect(coverOf(await db.getAllPlaylists(), pl), ['C:/art/d2.jpg']);
    });
  });

  group('getPlaylistsContainingSong', () {
    test('returns only the playlists that contain the song, by name', () async {
      await db.insertSong(
        Song(
          youtubeId: 'in_pl_song',
          title: 'T',
          author: 'A',
          filePath: 'C:/music/in_pl_song.m4a',
        ),
      );
      final song = (await db.getByYoutubeId('in_pl_song'))!;
      final zeta = await db.createPlaylist('zeta list');
      final alpha = await db.createPlaylist('Alpha list');
      await db.createPlaylist('Without it');
      await db.addSongToPlaylist(zeta.id!, song.id!);
      await db.addSongToPlaylist(alpha.id!, song.id!);

      final found = await db.getPlaylistsContainingSong(song.id!);
      expect(found.map((p) => p.name), ['Alpha list', 'zeta list']);

      await db.removeSongFromPlaylist(alpha.id!, song.id!);
      final after = await db.getPlaylistsContainingSong(song.id!);
      expect(after.map((p) => p.name), ['zeta list']);
    });
  });

  group('updateSongMeta', () {
    test('changes title/author only — keeps length and lyrics cache', () async {
      await insert('meta_id', duration: 200);
      await db.saveSyncedLyrics('meta_id', '[00:01.00]hello');

      await db.updateSongMeta('meta_id', title: 'New title', author: 'New');

      final s = (await db.getByYoutubeId('meta_id'))!;
      expect(s.title, 'New title');
      expect(s.author, 'New');
      expect(s.duration, 200);
      expect(await db.getSyncedLyrics('meta_id'), '[00:01.00]hello');
    });
  });
}

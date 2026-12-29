// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/data/util.dart';
import 'package:burbeat/features/downloads/state/collection_downloads.dart';
import 'package:burbeat/features/downloads/state/song_downloads.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/search/models/search_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeApi extends Fake implements DownloadService {
  final failing = <String>{};

  @override
  Future<Song> download(
    String url, {
    void Function(double progress)? onProgress,
    DownloadCancel? cancel,
    bool replacing = false,
    String quality = 'high',
  }) async {
    final id = Uri.parse(url).queryParameters['v']!;
    await Future<void>.delayed(Duration.zero);
    if (failing.contains(id)) throw Exception('no');
    final song = Song(
      youtubeId: id,
      title: 'Title $id',
      author: 'The Band',
      filePath: 'C:/none/$id.opus',
    );
    await DatabaseService().upsertSong(song);
    return song;
  }
}

String yt(int n) => 'song${'$n'.padLeft(7, '0')}';

void main() {
  group('links to a whole album or playlist', () {
    test('playlists and albums', () {
      expect(
        youtubeListId(
          'https://music.youtube.com/playlist?list=OLAK5uy_abcdefghijk&si=x',
        ),
        'OLAK5uy_abcdefghijk',
      );
      expect(
        youtubeListId('youtube.com/playlist?list=PLabcdefghijkl'),
        'PLabcdefghijkl',
      );
      expect(
        youtubeListId('https://music.youtube.com/browse/MPREb_abcdefghij'),
        'MPREb_abcdefghij',
      );
    });

    test('a song shared from a list stays a song', () {
      const url = 'https://www.youtube.com/watch?v=aBcDeFgHiJ4&list=PLabcdefg';
      expect(youtubeListId(url), isNull);
      expect(youtubeVideoId(url), 'aBcDeFgHiJ4');
    });

    test('not lists: mixes, other sites, artists', () {
      for (final url in [
        'https://www.youtube.com/playlist?list=RDabcdefghijk',
        'https://example.com/playlist?list=PLabcdefghijkl',
        'https://music.youtube.com/browse/UCabcdefghijkl',
        'https://www.youtube.com/playlist',
      ]) {
        expect(youtubeListId(url), isNull, reason: url);
      }
    });

    test('the server\'s answer', () {
      final c = LinkCollection.fromJson({
        'kind': 'album',
        'title': 'First',
        'author': 'The Band',
        'thumbnail_url': '',
        'year': '1999',
        'songs': [
          {
            'youtube_id': 'video000001',
            'title': 'One',
            'author': 'The Band',
            'duration': 200,
          },
        ],
      });
      expect(c.kind, 'Album');
      expect(c.thumbnailUrl, isNull);
      expect(c.songs.single.title, 'One');
    });
  });

  group('download all', () {
    final db = DatabaseService();
    late _FakeApi api;
    late LibraryModel library;
    late PlaylistsModel playlists;
    late SongDownloads downloads;
    var allowed = true;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final dir = await Directory.systemTemp.createTemp('burbeat_collection_');
      await databaseFactory.setDatabasesPath(dir.path);
    });

    setUp(() async {
      api = _FakeApi();
      allowed = true;
      final settings = SettingsService.inMemory();
      library = LibraryModel(settings);
      playlists = PlaylistsModel(settings);
      final d = await db.database;
      for (final t in ['playlist_songs', 'playlists', 'songs']) {
        await d.delete(t);
      }
      await library.load();
      await playlists.load();
      downloads = SongDownloads(api, library, allowed: () => allowed);
    });

    LinkCollection album(List<String> ids) => LinkCollection(
      isAlbum: true,
      title: 'First',
      author: 'The Band',
      songs: [
        for (final id in ids)
          SearchResult(
            youtubeId: id,
            title: 'Title $id',
            author: 'The Band',
            duration: 200,
          ),
      ],
    );

    CollectionDownloads all() => CollectionDownloads(
      downloads: downloads,
      library: library,
      playlists: playlists,
    );

    Future<List<String>> songsOf(String name) async {
      final p = playlists.playlists.firstWhere((p) => p.name == name);
      return [for (final s in await db.getPlaylistSongs(p.id!)) s.youtubeId];
    }

    test('a playlist of its name, in its order, as songs arrive', () async {
      // The second is in the library already; the fourth fails.
      await db.insertSong(
        Song(
          youtubeId: yt(2),
          title: 'Mine',
          author: 'The Band',
          filePath: 'C:/none/2.opus',
        ),
      );
      await library.load();
      api.failing.add(yt(4));
      final c = album([yt(1), yt(2), yt(3), yt(4)]);
      expect(all().missing(c), 3);

      final done = Completer<void>();
      final message = await all().downloadAll(c, done: done);
      expect(message, 'Downloading 3 songs into “First”.');
      expect(await songsOf('First'), contains(yt(2))); // here already
      await done.future;
      expect(await songsOf('First'), [yt(1), yt(2), yt(3)]);
      expect(all().missing(c), 1);

      // Again: the same playlist, and only what's missing downloads.
      api.failing.clear();
      final again = Completer<void>();
      expect(
        await all().downloadAll(c, done: again),
        'Downloading 1 song into “First”.',
      );
      await again.future;
      expect(await songsOf('First'), [yt(1), yt(2), yt(3), yt(4)]);
      expect(playlists.playlists.where((p) => p.name == 'First'), hasLength(1));
      expect(
        await all().downloadAll(c),
        'All of it is in your library: see “First”.',
      );
    });

    test('downloads off on mobile data: nothing starts', () async {
      allowed = false;
      final message = await all().downloadAll(album([yt(1)]));
      expect(message, SongDownloads.mobileDataOffMessage);
      expect(playlists.playlists, isEmpty);
    });
  });
}

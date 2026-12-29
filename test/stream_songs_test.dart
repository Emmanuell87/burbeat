// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/network/youtube_refusal.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/queue/data/queue_service.dart';
import 'package:burbeat/features/search/models/search_result.dart';
import 'package:burbeat/features/streaming/stream_songs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  group('Song.stream', () {
    test('is heard by streaming and keeps its place in a saved queue', () {
      final s = Song.stream(
        youtubeId: 'abcdefghijk',
        title: 'Title',
        author: 'Artist',
        thumbnailUrl: 'C:/covers/abcdefghijk.jpg',
        duration: 200,
      );
      expect(s.isStream, isTrue);
      expect(s.id, isNull);
      expect(s.filePath, 'stream:abcdefghijk');

      final back = Song.fromMap({...s.toMap(), 'id': null});
      expect(back.isStream, isTrue);
      expect(back.youtubeId, 'abcdefghijk');
      expect(back.thumbnailUrl, s.thumbnailUrl);
    });

    test('a downloaded song is not', () {
      final s = Song(
        youtubeId: 'abcdefghijk',
        title: 't',
        author: 'a',
        filePath: 'C:/music/abcdefghijk.m4a',
      );
      expect(s.isStream, isFalse);
    });

    test('empty names become "Unknown"', () {
      final s = Song.stream(youtubeId: 'abcdefghijk', title: ' ', author: '');
      expect(s.title, 'Unknown');
      expect(s.author, 'Unknown');
    });
  });

  group('QueueService.appendToBase', () {
    Song song(int i) => Song(
      youtubeId: 'song_0$i',
      title: 'Song $i',
      author: 'Artist',
      filePath: 'C:/none/song_0$i.m4a',
    );

    test('a radio goes after its song, which keeps playing', () {
      final q = QueueService()..setBaseQueue([song(0)]);
      q.appendToBase([song(1), song(2)]);
      expect(q.current, song(0));
      expect(q.baseActive, [song(0), song(1), song(2)]);
      expect(q.next(), song(1));
    });

    test('with shuffle on, the new songs go after the current one', () {
      final q = QueueService()..setBaseQueue([song(0), song(1)]);
      q.next();
      q.setShuffle(true);
      final before = q.baseActive.sublist(0, q.baseIndex + 1);
      q.appendToBase([song(2), song(3)]);
      expect(q.current, song(1));
      expect(q.baseActive.sublist(0, q.baseIndex + 1), before);
      expect(q.baseActive.toSet(), {song(0), song(1), song(2), song(3)});
      expect(q.baseOriginal, [song(0), song(1), song(2), song(3)]);
    });
  });

  group('QueueService.peekNext', () {
    final songs = [
      for (var i = 0; i < 3; i++)
        Song(
          youtubeId: 'song_0$i',
          title: 'Song $i',
          author: 'Artist',
          filePath: 'C:/none/song_0$i.m4a',
        ),
    ];

    /// peekNext names what next() then plays.
    void expectPeekMatchesNext(QueueService q) {
      final peek = q.peekNext;
      expect(q.next(), peek);
    }

    test('names the next song without moving', () {
      final q = QueueService()..setBaseQueue(songs);
      expect(q.peekNext, songs[1]);
      expect(q.current, songs[0]);
      expectPeekMatchesNext(q);
      expectPeekMatchesNext(q);
    });

    test('Up Next goes first', () {
      final extra = Song.stream(
        youtubeId: 'extra_song',
        title: 'x',
        author: 'y',
      );
      final q = QueueService()..setBaseQueue(songs);
      q.enqueueUpNext(extra);
      expect(q.peekNext?.youtubeId, 'extra_song');
      expectPeekMatchesNext(q);
    });

    test('at the end: nothing, or the first with repeat all', () {
      final q = QueueService()..setBaseQueue(songs, startAt: 2);
      expect(q.peekNext, isNull);
      q.setRepeat(RepeatMode.all);
      expect(q.peekNext, songs[0]);
      expectPeekMatchesNext(q);
    });

    test('repeat one: the same song', () {
      final q = QueueService()..setBaseQueue(songs);
      q.setRepeat(RepeatMode.one);
      expect(q.peekNext, songs[0]);
    });
  });

  group('StreamSongs', () {
    late LibraryModel library;
    late Directory covers;
    late List<http.Request> requests;
    late StreamSongs stream;

    /// What the server answers to "/radio" (null: an error).
    String? radioBody;

    const result = SearchResult(
      youtubeId: 'abcdefghijk',
      title: 'A song',
      author: 'An artist',
      duration: 180,
      thumbnailUrl: 'https://img.example/abc.jpg',
    );

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final dir = await Directory.systemTemp.createTemp('burbeat_stream_unit_');
      await databaseFactory.setDatabasesPath(dir.path);
    });

    setUp(() async {
      final settings = await SettingsService.open(
        await DatabaseService().database,
      );
      library = LibraryModel(settings);
      covers = await Directory.systemTemp.createTemp('burbeat_covers_');
      requests = [];
      radioBody = null;
      final client = MockClient((r) async {
        requests.add(r);
        if (r.url.path.startsWith('/radio/')) {
          final body = radioBody;
          return body == null
              ? http.Response('', 502)
              : http.Response(
                  body,
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
        }
        if (r.url.path == '/play/blocked/why') {
          return http.Response('{"why": "blocked"}', 200);
        }
        if (r.url.path == '/play/off/why') throw http.ClientException('off');
        if (r.url.path.endsWith('/prefetch')) return http.Response('{}', 202);
        if (r.url.host == 'img.example') {
          return http.Response.bytes([1, 2, 3], 200);
        }
        return http.Response('', 404);
      });
      stream = StreamSongs(
        settings: null,
        library: library,
        client: client,
        coversDir: () async => covers,
      );
    });

    tearDown(() => covers.delete(recursive: true));

    test('says why a song did not play', () async {
      expect(await stream.whyNot('blocked'), (
        serverOn: true,
        why: YoutubeRefusal.blocked,
      ));
      expect(await stream.whyNot('other'), (serverOn: true, why: null));
      expect(await stream.whyNot('off'), (serverOn: false, why: null));
    });

    test('a result not in the library streams, with its cover saved and '
        'the server told to start', () async {
      final song = await stream.songFor(result);
      expect(song.isStream, isTrue);
      expect(song.title, 'A song');
      expect(song.duration, 180);
      expect(File(song.thumbnailUrl!).readAsBytesSync(), [1, 2, 3]);
      expect(stream.coverUrlOf('abcdefghijk'), result.thumbnailUrl);
      await Future<void>.delayed(Duration.zero);
      expect(
        requests.where((r) => r.method == 'POST').map((r) => r.url.toString()),
        ['http://localhost:43817/play/abcdefghijk/prefetch?quality=high'],
      );
      expect(
        stream.mediaFor(song),
        'http://localhost:43817/play/abcdefghijk?quality=high',
      );
    });

    test('the server is asked once, and the cover is fetched once', () async {
      await stream.songFor(result);
      await stream.songFor(result);
      stream.prefetch('abcdefghijk');
      await Future<void>.delayed(Duration.zero);
      expect(requests.where((r) => r.method == 'POST'), hasLength(1));
      expect(requests.where((r) => r.url.host == 'img.example'), hasLength(1));
    });

    test('a failed request is asked again next time', () async {
      final failing = StreamSongs(
        settings: null,
        library: library,
        client: MockClient((r) async {
          requests.add(r);
          return http.Response('', 500);
        }),
        coversDir: () async => covers,
      );
      failing.prefetch('abcdefghijk');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      failing.prefetch('abcdefghijk');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(requests, hasLength(2));
    });

    test('the square album cover the server finds goes first', () async {
      final square = StreamSongs(
        settings: null,
        library: library,
        client: MockClient((r) async {
          requests.add(r);
          if (r.url.path == '/artwork/abcdefghijk') {
            return http.Response(
              '{"youtube_id": "abcdefghijk", '
              '"thumbnail_url": "https://big.example/square=w1200-h1200"}',
              200,
            );
          }
          if (r.url.host == 'big.example') {
            return http.Response.bytes([9, 9], 200);
          }
          return http.Response('{}', 202);
        }),
        coversDir: () async => covers,
      );
      final song = await square.songFor(result);
      expect(File(song.thumbnailUrl!).readAsBytesSync(), [9, 9]);
      expect(requests.where((r) => r.url.host == 'img.example'), isEmpty);
    });

    test('a music video from another device gets its own thumbnail '
        '(it has no square cover)', () async {
      final video = StreamSongs(
        settings: null,
        library: library,
        client: MockClient((r) async {
          requests.add(r);
          if (r.url.path == '/artwork/aBcDeFgHiJ4') {
            return http.Response(
              '{"youtube_id": "aBcDeFgHiJ4", "thumbnail_url": null}',
              200,
            );
          }
          // This video has no full-resolution thumbnail.
          if (r.url.path == '/vi/aBcDeFgHiJ4/hqdefault.jpg') {
            return http.Response.bytes([4, 2], 200);
          }
          return http.Response('', 404);
        }),
        coversDir: () async => covers,
      );
      final kept = await video.keptCoverFor('aBcDeFgHiJ4');
      expect(kept, isNotNull);
      expect(File(kept!).readAsBytesSync(), [4, 2]);
      expect(
        [for (final r in requests) r.url.toString()],
        containsAllInOrder([
          contains('/artwork/aBcDeFgHiJ4'),
          'https://i.ytimg.com/vi/aBcDeFgHiJ4/maxresdefault.jpg',
          'https://i.ytimg.com/vi/aBcDeFgHiJ4/hqdefault.jpg',
        ]),
      );
      // A local import has no YouTube thumbnail to look for.
      requests.clear();
      expect(await video.keptCoverFor('lclXXXXXXXX'), isNull);
      expect(requests.where((r) => r.url.host == 'i.ytimg.com'), isEmpty);
    });

    test('covers are asked for in their largest size', () {
      expect(
        StreamSongs.largestCover(
          'https://yt3.googleusercontent.com/abc=w120-h120-l90-rj',
        ),
        'https://yt3.googleusercontent.com/abc=w1200-h1200-l90-rj',
      );
      expect(
        StreamSongs.largestCover(
          'https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg?sqp=x&rs=y',
        ),
        'https://i.ytimg.com/vi/abcdefghijk/maxresdefault.jpg',
      );
      expect(
        StreamSongs.largestCover('https://img.example/abc.jpg'),
        'https://img.example/abc.jpg',
      );
    });

    test('without a cover it still plays (the placeholder shows)', () async {
      final song = await stream.songFor(
        const SearchResult(
          youtubeId: 'zyxwvutsrqp',
          title: 't',
          author: 'a',
          duration: 0,
        ),
      );
      expect(song.isStream, isTrue);
      expect(song.thumbnailUrl, isNull);
    });

    test('a radio comes as songs to queue: downloaded ones from the '
        'library, the rest streamed with their large covers', () async {
      final mine = Song(
        id: 7,
        youtubeId: 'mineminemin',
        title: 'Mine',
        author: 'Me',
        filePath: 'C:/music/mine.m4a',
      );
      library.add(mine);
      radioBody =
          '[{"youtube_id": "radioradio1", "title": "Canción", '
          '"author": "Ñu", "duration": 200, '
          '"thumbnail_url": "https://img.example/r1=w60-h60"}, '
          '{"youtube_id": "mineminemin", "title": "Mine", "author": "Me", '
          '"duration": 100, "thumbnail_url": ""}]';
      final songs = await stream.radioFor('abcdefghijk');
      expect(songs.map((s) => s.youtubeId), ['radioradio1', 'mineminemin']);
      expect(songs[0].isStream, isTrue);
      expect(songs[0].title, 'Canción');
      expect(songs[0].author, 'Ñu');
      expect(songs[0].duration, 200);
      expect(File(songs[0].thumbnailUrl!).readAsBytesSync(), [1, 2, 3]);
      expect(songs[1], mine);
      await Future<void>.delayed(Duration.zero);
      // Neither fetched ahead (the queue asks for the next one) nor its
      // cover looked up on the server: radios bring album covers.
      expect(requests.where((r) => r.method == 'POST'), isEmpty);
      expect(requests.where((r) => r.url.path.startsWith('/artwork')), isEmpty);
      expect(
        requests
            .where((r) => r.url.host == 'img.example')
            .map((r) => '${r.url}'),
        ['https://img.example/r1=w1200-h1200'],
      );
    });

    test('without a radio from the server, nothing follows', () async {
      expect(await stream.radioFor('abcdefghijk'), isEmpty);
      radioBody = 'not json';
      expect(await stream.radioFor('abcdefghijk'), isEmpty);
    });

    test('a downloaded song plays its file', () async {
      final mine = Song(
        id: 7,
        youtubeId: 'abcdefghijk',
        title: 'A song',
        author: 'An artist',
        filePath: 'C:/music/abcdefghijk.m4a',
      );
      library.add(mine);
      final song = await stream.songFor(result);
      expect(song, mine);
      expect(stream.mediaFor(song), 'C:/music/abcdefghijk.m4a');
      expect(requests, isEmpty);
    });
  });
}

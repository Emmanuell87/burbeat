// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/platform/network_watch.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/state/song_downloads.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/remote/state/remote_target.dart';
import 'package:burbeat/features/search/models/search_result.dart';
import 'package:burbeat/features/settings/state/playback_settings.dart';
import 'package:burbeat/features/streaming/keep_playing.dart';
import 'package:burbeat/features/streaming/stream_songs.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A queue that's on its last song (or not), and what was added after it.
class _Queue extends ChangeNotifier implements QueueStateModel {
  Song? playing;
  Song? coming;
  RepeatMode repeat = RepeatMode.off;
  List<Song>? added;
  List<Song> list = const [];
  List<Song> waiting = const [];

  /// Where the list is, during a song of Up Next.
  Song? listAt;

  @override
  Song? get current => playing;
  @override
  Song? get peekNext => coming;
  @override
  List<Song> get baseOriginal => list;
  @override
  List<Song> get baseActive => list;
  @override
  int get baseIndex => list.indexOf(listAt ?? playing!);
  @override
  List<Song> get upNext => waiting;
  @override
  RepeatMode get repeatMode => repeat;
  @override
  QueueSource? get playingFrom => (kind: 'Playlist', name: 'Mine');

  @override
  bool appendToBase(List<Song> songs, {required QueueSource? from}) {
    added = songs;
    return true;
  }

  @override
  RemoteTarget? remote;
  @override
  int listsPlayed = 0;

  Set<String> dropped = {};

  @override
  void dropFromBase(Set<String> ids) {
    dropped = {...dropped, ...ids};
    list = [
      for (final s in list)
        if (!ids.contains(s.youtubeId)) s,
    ];
    notifyListeners();
  }

  void changed() => notifyListeners();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _There implements RemoteTarget {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _NoDownloads extends DownloadService {
  @override
  Future<Song> download(
    String url, {
    void Function(double progress)? onProgress,
    DownloadCancel? cancel,
    bool replacing = false,
    String quality = 'high',
  }) => Completer<Song>().future;
}

void main() {
  late StreamController<bool> network;
  late PlaybackSettings prefs;

  setUp(() {
    network = StreamController<bool>();
    prefs = PlaybackSettings(
      SettingsService.inMemory(),
      network: NetworkWatch.from(network.stream),
    );
  });

  tearDown(() => network.close());

  Future<void> onMobileData(bool mobile) async {
    network.add(mobile);
    await Future<void>.delayed(Duration.zero);
  }

  group('PlaybackSettings', () {
    test('defaults: radio on, keep playing on, high on Wi‑Fi, normal on '
        'mobile data, large covers, streaming on data', () async {
      expect(prefs.radioAfterSearch, isTrue);
      expect(prefs.keepPlaying, isTrue);
      expect(prefs.streamQuality, StreamQuality.high);
      await onMobileData(true);
      expect(prefs.streamQuality, StreamQuality.normal);
      expect(prefs.canStream, isTrue);
      expect(prefs.canDownload, isTrue);
      expect(prefs.smallArt, isFalse);
    });

    test('mobile data choices apply only on mobile data', () async {
      await prefs.setStreamOnMobile(false);
      await prefs.setDownloadOnMobile(false);
      await prefs.setSmallArtOnMobile(true);
      expect(prefs.canStream, isTrue);
      expect(prefs.canDownload, isTrue);
      expect(prefs.smallArt, isFalse);
      await onMobileData(true);
      expect(prefs.canStream, isFalse);
      expect(prefs.canDownload, isFalse);
      expect(prefs.smallArt, isTrue);
    });

    test('changes are told, and kept', () async {
      final settings = SettingsService.inMemory();
      final p = PlaybackSettings(settings);
      var told = 0;
      p.addListener(() => told++);
      await p.setStreamQualityWifi(StreamQuality.low);
      expect(told, 1);
      expect(PlaybackSettings(settings).streamQualityWifi, StreamQuality.low);
    });

    test('normalized loudness: Normal, until another is picked', () async {
      final settings = SettingsService.inMemory();
      expect(PlaybackSettings(settings).loudness, Loudness.normal);
      await PlaybackSettings(settings).setLoudness(Loudness.quiet);
      expect(PlaybackSettings(settings).loudness, Loudness.quiet);
      expect(Loudness.quiet.lufs, lessThan(Loudness.loud.lufs));
    });
  });

  group('StreamSongs with Settings', () {
    late Directory covers;
    late List<http.Request> requests;
    late StreamSongs streams;

    setUp(() {
      covers = Directory.systemTemp.createTempSync('burbeat_quality_covers_');
      requests = [];
      streams = StreamSongs(
        settings: null,
        library: LibraryModel(SettingsService.inMemory()),
        coversDir: () async => covers,
        prefs: prefs,
        client: MockClient((r) async {
          requests.add(r);
          if (r.url.host == 'img.example') {
            return http.Response.bytes([1, 2, 3], 200);
          }
          if (r.url.path.endsWith('/prefetch')) {
            return http.Response('{}', 202);
          }
          return http.Response('', 404);
        }),
      );
    });

    tearDown(() => covers.delete(recursive: true));

    final song = Song.stream(youtubeId: 'abcdefghijk', title: 'A', author: 'B');

    test('the quality follows the network', () async {
      expect(streams.mediaFor(song), endsWith('quality=high'));
      await prefs.setStreamQualityMobile(StreamQuality.low);
      await onMobileData(true);
      expect(streams.mediaFor(song), endsWith('quality=low'));
      streams.prefetch('abcdefghijk');
      await Future<void>.delayed(Duration.zero);
      expect(requests.single.url.query, 'quality=low');
    });

    test('small covers on mobile data: the search\'s own, as it is', () async {
      await prefs.setSmallArtOnMobile(true);
      await onMobileData(true);
      final s = await streams.songFor(
        const SearchResult(
          youtubeId: 'abcdefghijk',
          title: 'A',
          author: 'B',
          duration: 1,
          thumbnailUrl: 'https://img.example/a=w120-h120',
        ),
      );
      expect(s.thumbnailUrl, endsWith('abcdefghijk.sm.jpg'));
      expect(requests.where((r) => r.method == 'GET').map((r) => '${r.url}'), [
        'https://img.example/a=w120-h120',
      ]);
    });
  });

  test('downloads off on mobile data are refused', () async {
    await prefs.setDownloadOnMobile(false);
    await onMobileData(true);
    final downloads = SongDownloads(
      _NoDownloads(),
      LibraryModel(SettingsService.inMemory()),
      allowed: () => prefs.canDownload,
    );
    expect(
      await downloads.download(SongDownloads.linkFor('abcdefghijk')),
      SongDownloads.mobileDataOffMessage,
    );
    expect(downloads.isBusy, isFalse);
  });

  group('KeepPlaying', () {
    late _Queue queue;
    late List<String> asked;

    late Map<String, List<(String, String)>> radios;

    setUp(() {
      queue = _Queue();
      asked = [];
      radios = {
        'lastlastlas': [('radioradio1', 'Like it')],
      };
      final streams = StreamSongs(
        settings: null,
        library: LibraryModel(SettingsService.inMemory()),
        coversDir: () async => Directory.systemTemp.createTempSync(),
        client: MockClient((r) async {
          // The radios asked for (not the covers of its songs).
          if (!r.url.path.startsWith('/radio/')) return http.Response('', 404);
          asked.add(r.url.path);
          final seed = r.url.pathSegments.last;
          return http.Response(
            jsonEncode([
              for (final (id, title) in radios[seed] ?? const [])
                {'youtube_id': id, 'title': title, 'author': 'X'},
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final keep = KeepPlaying(
        queue: queue,
        prefs: prefs,
        streams: streams,
        again: const [Duration(milliseconds: 60)],
      );
      addTearDown(keep.dispose);
    });

    final last = Song(
      id: 1,
      youtubeId: 'lastlastlas',
      title: 'Last',
      author: 'X',
      filePath: 'C:/music/last.m4a',
    );

    Future<void> reachLast() async {
      queue
        ..playing = last
        ..coming = null
        ..changed();
      for (var i = 0; i < 50 && queue.added == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('off: the list just ends', () async {
      await prefs.setKeepPlaying(false);
      await reachLast();
      expect(asked, isEmpty);
      expect(queue.added, isNull);
    });

    test('on: the last song brings its radio, once', () async {
      await prefs.setKeepPlaying(true);
      await reachLast();
      expect(asked, ['/radio/lastlastlas']);
      expect(queue.added!.single.youtubeId, 'radioradio1');
      queue.changed();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(asked, hasLength(1));
    });

    Song song(String id, String title) => Song(
      youtubeId: id,
      title: title,
      author: 'X',
      filePath: 'C:/music/$id.m4a',
    );

    test('the same list played again brings it again', () async {
      await prefs.setKeepPlaying(true);
      await reachLast();
      queue
        ..added = null
        ..listsPlayed = 1;
      await reachLast();
      expect(asked, hasLength(2));
      expect(queue.added!.single.youtubeId, 'radioradio1');
    });

    test('another song meanwhile, and back to the last: it comes', () async {
      await prefs.setKeepPlaying(true);
      await reachLast();
      queue
        ..added = null
        ..playing = song('firstfirst1', 'First')
        ..coming = last
        ..changed();
      await reachLast();
      expect(queue.added, isNotNull);
    });

    test('a radio that failed is asked for again, not for ever', () async {
      await prefs.setKeepPlaying(true);
      final there = radios;
      radios = {};
      await reachLast(); // waits past the second try
      expect(asked, hasLength(2));
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(asked, hasLength(2));

      asked.clear();
      queue.listsPlayed = 1;
      queue.changed();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(queue.added, isNull);
      radios = there;
      await reachLast();
      expect(queue.added!.single.youtubeId, 'radioradio1');
    });

    test('not for the queue of the device this one controls', () async {
      await prefs.setKeepPlaying(true);
      queue.remote = _There();
      await reachLast();
      expect(asked, isEmpty);
      queue.remote = null; // it plays here now
      await reachLast();
      expect(queue.added, isNotNull);
    });

    test('the radios of several of the list, taking turns, without what it '
        'has', () async {
      await prefs.setKeepPlaying(true);
      queue.list = [
        song('firstfirst1', 'First'),
        song('lcl12345678', 'A file'),
        song('second22222', 'Second'),
        last,
      ];
      radios = {
        'lastlastlas': [
          ('radiolast01', 'A'),
          ('second22222', 'Second'),
          ('radiolast02', 'B'),
        ],
        'firstfirst1': [
          ('radiofirst1', 'First (Live)'), // the list's, another version
          ('radiolast01', 'A'), // twice
          ('radiofirst2', 'C'),
        ],
        'second22222': [('radiosecond', 'D'), ('radiosecon2', 'c')],
      };
      await reachLast();
      expect(asked.first, '/radio/lastlastlas');
      expect(asked.toSet(), {
        '/radio/lastlastlas',
        '/radio/firstfirst1',
        '/radio/second22222',
      });
      final got = [for (final s in queue.added!) s.title];
      expect(got.take(2), ['A', 'D']);
      expect(got.toSet().length, got.length);
      expect({for (final t in got) t.toLowerCase()}, {'a', 'b', 'c', 'd'});
    });

    test('when what it added ends too, more come from the list\'s own '
        'songs', () async {
      await prefs.setKeepPlaying(true);
      queue.list = [song('firstfirst1', 'First'), last];
      await reachLast();
      asked.clear();
      queue
        ..list = [...queue.list, ...queue.added!]
        ..playing = queue.added!.single
        ..added = null
        ..changed();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(asked.toSet(), {
        '/radio/radioradio1',
        '/radio/firstfirst1',
        '/radio/lastlastlas',
      });
    });

    test('not the songs of Up Next either, waiting or heard', () async {
      await prefs.setKeepPlaying(true);
      radios = {
        'lastlastlas': [
          ('waitingwait', 'Waiting'),
          ('heardheard1', 'Heard'),
          ('otherheard1', 'Heard (Live)'),
          ('radioradio1', 'One'),
        ],
      };
      queue
        ..list = [last]
        ..listAt = last
        ..waiting = [song('waitingwait', 'Waiting')]
        ..playing = song('heardheard1', 'Heard')
        ..coming = queue.waiting.first
        ..changed();
      await reachLast();
      expect([for (final s in queue.added!) s.title], ['One']);
    });

    test('repeat turned on during the list: what was added goes at once, '
        'also with a song of Up Next on', () async {
      await prefs.setKeepPlaying(true);
      queue.list = [song('firstfirst1', 'First'), last];
      final mine = queue.list;
      await reachLast();
      queue
        ..list = [...mine, ...queue.added!]
        ..listAt = last
        ..playing = song('upnextupnex', 'Up')
        ..repeat = RepeatMode.all
        ..changed();
      expect(queue.list, mine);
    });

    test('repeat turned on during what was added: it plays to its end, '
        'then only the list repeats', () async {
      await prefs.setKeepPlaying(true);
      radios = {
        'lastlastlas': [('radioradio1', 'One'), ('radioradio2', 'Two')],
      };
      final mine = [song('firstfirst1', 'First'), last];
      queue.list = mine;
      await reachLast();
      queue
        ..list = [...mine, ...queue.added!]
        ..playing = queue.added!.first
        ..coming = queue.added!.last
        ..added = null
        ..changed();
      expect(queue.dropped, isEmpty);

      queue
        ..repeat = RepeatMode.all
        ..coming = mine.first
        ..changed();
      expect(queue.dropped, isEmpty);
      // A song of Up Next meanwhile doesn't change it.
      queue
        ..listAt = queue.playing
        ..playing = song('upnextupnex', 'Up')
        ..changed();
      expect(queue.dropped, isEmpty);

      queue
        ..listAt = null
        ..playing = mine.first
        ..coming = last
        ..changed();
      expect(queue.list, mine);

      // Off again: more at the end, but not what was heard already.
      asked.clear();
      queue.repeat = RepeatMode.off;
      await reachLast();
      expect(asked, isNotEmpty);
      expect([for (final s in queue.added!) s.title], ['Two']);
    });

    test('not with repeat on, nor while streaming is off', () async {
      await prefs.setKeepPlaying(true);
      queue.repeat = RepeatMode.all;
      await reachLast();
      expect(asked, isEmpty);
      queue.repeat = RepeatMode.off;
      await prefs.setStreamOnMobile(false);
      await onMobileData(true);
      await reachLast();
      expect(asked, isEmpty);
    });
  });
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// A phone with its own server, leaving home while it plays the PC's songs:
// whatever goes silent on the way, the next one ends up sounding by itself.
// With the real player (media_kit / libmpv) and the real relay.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/network/youtube_refusal.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/player/data/audio/mpv_platform_options.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/streaming/song_rescue.dart';
import 'package:burbeat/features/sync/state/library_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/media_env.dart';

const _songs = ['pcsong00001', 'pcsong00002', 'lclsong0001'];

void main() {
  final skip = MediaEnv.skipReason;
  late MediaEnv env;
  late Directory dir;
  late HttpServer own;
  late DatabaseService db;
  late PlayerStateModel player;
  late QueueStateModel queue;
  late LibrarySync sync;
  late SongRescue rescue;

  /// The PC answers that it's there / gives the songs' audio.
  late bool pcThere, pcGives;

  /// It starts giving it, and nothing more comes: no end, no error.
  late bool pcStalls;

  /// Times the phone's server fails before it has internet.
  late int offline;
  late List<String> askedOwn;
  late List<YoutubeRefusal?> givenUp;

  Future<http.StreamedResponse> pc(http.BaseRequest r, _) async {
    http.StreamedResponse json(Object body) =>
        http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(body))), 200);
    if (r.url.path.startsWith('/library/audio/')) {
      // Nothing comes: neither the song nor a refusal.
      if (!pcGives) return Completer<http.StreamedResponse>().future;
      final bytes = File(env.files['tone']!.path).readAsBytesSync();
      final body = StreamController<List<int>>();
      body.add(pcStalls ? bytes.sublist(0, 200) : bytes);
      if (!pcStalls) unawaited(body.close());
      return http.StreamedResponse(
        body.stream,
        200,
        contentLength: bytes.length,
        headers: {'content-type': 'audio/mp4'},
      );
    }
    if (!pcThere) throw http.ClientException('unreachable');
    return switch (r.url.path) {
      '/pair/check' => json({'device': 'phone'}),
      '/library/sync' => json({
        'rev': 1,
        'songs': <Object>[],
        'playlists': <Object>[],
        'entries': <Object>[],
        'on_pc': _songs,
      }),
      _ => http.StreamedResponse(const Stream.empty(), 404),
    };
  }

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null; // the test's own would answer 400
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    env = await MediaEnv.create({'tone': 30});
    own = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    own.listen((r) async {
      askedOwn.add(r.uri.pathSegments.last);
      if (offline-- > 0) {
        r.response.statusCode = 502;
      } else {
        final bytes = File(env.files['tone']!.path).readAsBytesSync();
        r.response
          ..contentLength = bytes.length
          ..add(bytes);
      }
      await r.response.close().catchError((_) {});
    });
  });

  tearDownAll(() async {
    if (skip != null) return;
    await own.close(force: true);
    await env.dispose();
  });

  setUp(() async {
    if (skip != null) return;
    pcThere = pcGives = true;
    pcStalls = false;
    offline = 0;
    askedOwn = [];
    givenUp = [];
    dir = await Directory.systemTemp.createTemp('burbeat_rescue_');
    db = DatabaseService.at(p.join(dir.path, 'r.db'));
    final settings = await SettingsService.open(await db.database)
      ..ownServer = true;
    await settings.setApiUrl('http://100.64.0.5:43817');
    await settings.setSyncKey('k');
    player = PlayerStateModel();
    await applyPlatformAudioOptions(player.player);
    queue = QueueStateModel(player);
    player.attachQueue(queue);
    sync = LibrarySync(
      settings: settings,
      library: LibraryModel(settings, db: db),
      playlists: PlaylistsModel(settings, db: db),
      client: MockClient.streaming(pc),
      recentDir: () async =>
          Directory(p.join(dir.path, 'recent'))..createSync(recursive: true),
    );
    await sync.syncNow();
    expect(sync.isOnPc(_songs.first), isTrue);
    queue
      ..mediaFor = ((s) =>
          sync.sourceFor(s.youtubeId) ??
          'http://127.0.0.1:${own.port}/play/${s.youtubeId}')
      ..outOfReach = ((s) => sync.outOfReach(s));
    sync.addListener(queue.refreshSource); // as main.dart does
    rescue = SongRescue(
      player: player,
      queue: queue,
      sync: sync,
      ownServer: () => true,
      whyNot: (_) async => (serverOn: true, why: YoutubeRefusal.offline),
      onGivenUp: (_, _, why) => givenUp.add(why),
      pcPatience: const Duration(seconds: 3),
      retryAfter: const Duration(milliseconds: 300),
    );
  });

  tearDown(() async {
    if (skip != null) return;
    rescue.dispose();
    player.dispose();
    sync.dispose();
    await (await db.database).close();
    await dir.delete(recursive: true).catchError((_) => dir);
  });

  void play(String id) => queue.setBaseQueue([
    Song.stream(youtubeId: id, title: id, author: 'test'),
  ]);

  Future<void> until(bool Function() done, {int seconds = 10}) async {
    for (var i = 0; i < seconds * 20 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue);
  }

  bool sounds() => !player.waitingForSound && player.position > Duration.zero;

  test('from the PC while it gives it: nothing to rescue', () async {
    play(_songs[0]);
    await until(sounds);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(askedOwn, isEmpty);
  }, skip: skip);

  test('the PC still answers at first, and is gone a moment later: from the '
      "phone's server", () async {
    pcGives = false;
    play(_songs[0]);
    // Past the first check, which it answers.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(askedOwn, isEmpty);
    pcThere = false;
    await until(sounds);
    expect(askedOwn, contains(_songs[0]));
    expect(player.id, _songs[0]);
    expect(givenUp, isEmpty);
  }, skip: skip);

  test('the Wi‑Fi goes with the song half way: the same, in seconds', () async {
    pcStalls = true;
    play(_songs[0]);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    pcThere = false;
    await until(sounds, seconds: 6);
    expect(askedOwn, contains(_songs[0]));
  }, skip: skip);

  test('the PC goes on answering but the song never comes: the same, and it '
      "doesn't go back to the PC", () async {
    pcGives = false;
    play(_songs[1]);
    await until(sounds);
    expect(askedOwn, contains(_songs[1]));
    await sync.syncNow();
    expect(sync.pcReachable, isTrue);
    expect(player.currentFile, contains('/play/'));
    // Only for that song.
    expect(sync.sourceFor(_songs[1]), isNull);
    expect(sync.sourceFor(_songs[0]), isNotNull);
  }, skip: skip);

  test('only on the PC, which answers: it waits for it', () async {
    pcGives = false;
    play(_songs[2]);
    await Future<void>.delayed(const Duration(seconds: 5));
    expect(askedOwn, isEmpty);
    expect(player.waitingForSound, isTrue);
  }, skip: skip);

  test('no internet for a while: again by itself until it sounds', () async {
    pcThere = pcGives = false;
    offline = 3;
    play(_songs[0]);
    await until(sounds, seconds: 15);
    expect(player.id, _songs[0]);
    expect(givenUp, isEmpty);
  }, skip: skip);

  test('no internet at all: it says so once, and stops', () async {
    pcThere = pcGives = false;
    offline = 1000;
    play(_songs[0]);
    await until(() => givenUp.isNotEmpty, seconds: 20);
    final asked = askedOwn.length;
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(givenUp, [YoutubeRefusal.offline]);
    expect(askedOwn, hasLength(asked));
  }, skip: skip);

  test('paused while it waits: it stays paused', () async {
    pcGives = false;
    play(_songs[0]);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await player.pause();
    pcThere = false;
    await Future<void>.delayed(const Duration(seconds: 5));
    expect(player.isPlaying, isFalse);
    expect(askedOwn, isEmpty);
    await player.play(); // now it's wanted
    await until(sounds);
  }, skip: skip);
}

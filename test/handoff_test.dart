// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/handoff/state/handoff.dart';
import 'package:burbeat/features/handoff/widgets/handoff_card.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/remote/state/remote_target.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A player without the audio engine: opening a song "plays" it.
class FakePlayer extends ChangeNotifier implements PlayerStateModel {
  @override
  bool justEnded = false;
  @override
  String? id;
  @override
  bool isPlaying = false;
  @override
  Duration position = Duration.zero;
  @override
  String? currentFile;
  @override
  Duration duration = Duration.zero;
  @override
  double volume = 1;
  @override
  RemoteTarget? remote;
  Duration? startedAt;

  /// Gapless: nothing waits here.
  @override
  void preloadNext(String? trackId, String? filePath) {}

  @override
  void openTrack({
    required String filePath,
    required String title,
    required String author,
    required String trackId,
    String? background,
    bool reveal = false,
    bool play = true,
  }) {
    id = trackId;
    currentFile = filePath;
    isPlaying = play;
    position = Duration.zero;
    notifyListeners();
  }

  @override
  Future<void> openTrackAt({
    required String filePath,
    required String title,
    required String author,
    required String trackId,
    required Duration at,
    String? background,
    bool play = true,
  }) async {
    openTrack(
      filePath: filePath,
      title: title,
      author: author,
      trackId: trackId,
      play: play,
    );
    position = startedAt = at;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The PC's server, as far as "Continue here" goes. Who asks: the PC (no
/// key) or the phone ("Bearer key1").
class FakeServer {
  final states = <String, Map<String, dynamic>>{};
  final taken = <String, String>{};
  static const names = {'pc': 'Desk', 'd1': 'Galaxy'};

  http.Client clientFor(String device) => MockClient((req) async {
    http.Response json(Object body, [int status = 200]) =>
        http.Response(jsonEncode(body), status);
    final path = req.url.path;
    if (req.method == 'PUT' && path == '/now') {
      final state = jsonDecode(req.body) as Map<String, dynamic>;
      final by = taken.remove(device);
      if (state['song'] == null || by != null) {
        states.remove(device);
      } else {
        states[device] = {...state, 'device': device, 'name': names[device]};
      }
      return json({'taken_by': by});
    }
    if (req.method == 'GET' && path == '/now') {
      return json([
        for (final e in states.entries)
          if (e.key != device) e.value,
      ]);
    }
    final take = RegExp(r'^/now/(\w+)/take$').firstMatch(path);
    if (req.method == 'POST' && take != null) {
      final from = take.group(1)!;
      final s = states.remove(from);
      if (s == null) return json({'detail': 'no'}, 404);
      // Paused there: nothing to stop.
      if (s['playing'] == true) taken[from] = names[device]!;
      return json(s);
    }
    return json({'detail': 'no'}, 404);
  });
}

void main() {
  late Directory dir;
  var n = 0;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('burbeat_handoff_');
  });

  Song stream(String id) =>
      Song.stream(youtubeId: id, title: 'Song $id', author: 'Test Band');

  Future<
    ({
      Handoff handoff,
      FakePlayer player,
      QueueStateModel queue,
      LibraryModel library,
    })
  >
  device(FakeServer server, String id, {DateTime Function()? clock}) async {
    final db = DatabaseService.at(p.join(dir.path, 'h${n++}.db'));
    final settings = await SettingsService.open(await db.database);
    final library = LibraryModel(settings, db: db);
    await library.load();
    final player = FakePlayer();
    final queue = QueueStateModel(player);
    final handoff = Handoff(
      settings: settings,
      isOn: () => true,
      player: player,
      queue: queue,
      library: library,
      client: server.clientFor(id),
      pause: player.pause,
      clock: clock,
    );
    return (handoff: handoff, player: player, queue: queue, library: library);
  }

  test('the phone continues what the PC plays, and the PC pauses', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');

    pc.queue.setBaseQueue(
      [
        stream('aaaaaaaaaa1'),
        stream('bbbbbbbbbb2'),
        stream('cccccccccc3'),
        stream('lclXXXXXXXX'),
      ],
      startAt: 1,
      from: (kind: 'playlist', name: 'Road trip'),
    );
    pc.queue.enqueueUpNext(stream('zzzzzzzzzz9'));
    pc.queue.setRepeat(RepeatMode.all);
    pc.player.position = const Duration(seconds: 87);
    await pc.handoff.reportNow();

    // A local import (lcl…) can't play elsewhere: it isn't sent.
    expect(
      [for (final s in server.states['pc']!['queue'] as List) s['id']],
      ['aaaaaaaaaa1', 'bbbbbbbbbb2', 'cccccccccc3'],
    );

    await phone.handoff.look();
    final offer = phone.handoff.offer!;
    expect(offer.name, 'Desk');
    expect(offer.title, 'Song bbbbbbbbbb2');
    expect(offer.position, const Duration(seconds: 87));

    expect(await phone.handoff.continueHere(), isNull);
    expect(phone.player.id, 'bbbbbbbbbb2');
    expect(phone.player.isPlaying, isTrue);
    expect(phone.player.startedAt, const Duration(seconds: 87));
    expect(
      [for (final s in phone.queue.baseActive) s.youtubeId],
      ['aaaaaaaaaa1', 'bbbbbbbbbb2', 'cccccccccc3'],
    );
    expect([for (final s in phone.queue.upNext) s.youtubeId], ['zzzzzzzzzz9']);
    expect(phone.queue.repeatMode, RepeatMode.all);
    expect(phone.queue.playingFrom?.name, 'Road trip');
    expect(phone.handoff.offer, isNull);

    // The PC hears it on its next report and pauses.
    final heard = pc.handoff.continuedElsewhere.first;
    await pc.handoff.reportNow();
    expect(pc.player.isPlaying, isFalse);
    expect(await heard, 'Galaxy');
  });

  test('paused here when the phone took it: playing again stays', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');
    pc.queue.setBaseQueue([stream('aaaaaaaaaa1')]);
    await pc.player.pause();
    pc.player.position = const Duration(seconds: 20);
    await pc.handoff.reportNow();
    await phone.handoff.look();
    expect(await phone.handoff.continueHere(), isNull);

    // Farther on in the phone: offered back here.
    phone.player.position = const Duration(minutes: 1);
    await phone.handoff.reportNow();
    await pc.handoff.look();
    expect(pc.handoff.offer?.position, const Duration(minutes: 1));

    pc.player.isPlaying = true;
    await pc.handoff.reportNow();
    expect(pc.player.isPlaying, isTrue);
  });

  test('songs that come into the queue are told, also while paused', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final server = FakeServer();
    final pc = await device(server, 'pc');
    addTearDown(pc.handoff.dispose);
    pc.handoff.start();
    List<Object?> told() => [
      for (final s in server.states['pc']?['queue'] as List? ?? const [])
        (s as Map)['id'],
    ];
    const soon = Duration(milliseconds: 800);
    pc.queue.setBaseQueue([stream('aaaaaaaaaa1')]);
    await pc.player.pause();
    await Future<void>.delayed(soon);
    expect(told(), ['aaaaaaaaaa1']);

    pc.queue.appendToBase([stream('bbbbbbbbbb2')], from: null); // its radio
    await Future<void>.delayed(soon);
    expect(told(), ['aaaaaaaaaa1', 'bbbbbbbbbb2']);
    pc.queue.removeBaseAt(1);
    await Future<void>.delayed(soon);
    expect(told(), ['aaaaaaaaaa1']);
  });

  test('the device just left offers nothing back for that song', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');
    pc.queue.setBaseQueue([stream('aaaaaaaaaa1'), stream('bbbbbbbbbb2')]);
    pc.player.position = const Duration(seconds: 20);
    await pc.handoff.reportNow();
    await phone.handoff.look();
    await phone.handoff.continueHere();
    await pc.handoff.reportNow(); // hears it: pauses
    expect(pc.player.isPlaying, isFalse);

    // The phone plays on, far from where the PC stopped: still nothing.
    phone.player.position = const Duration(minutes: 2);
    await phone.handoff.reportNow();
    await pc.handoff.look();
    expect(pc.handoff.offer, isNull);

    // Another song there: offered.
    phone.queue.next();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await phone.handoff.reportNow();
    await pc.handoff.look();
    expect(pc.handoff.offer?.title, 'Song bbbbbbbbbb2');
  });

  test(
    'the same song at about the same second here: nothing to continue',
    () async {
      final server = FakeServer();
      var now = DateTime(2026, 12, 18, 12);
      final pc = await device(server, 'pc');
      final phone = await device(server, 'd1', clock: () => now);
      pc.queue.setBaseQueue([stream('aaaaaaaaaa1')]);
      pc.player.position = const Duration(seconds: 20);
      await pc.handoff.reportNow();

      phone.queue.setBaseQueue([stream('aaaaaaaaaa1')]);
      await phone.player.pause();
      phone.player.position = const Duration(seconds: 22);
      await phone.handoff.look();
      expect(phone.handoff.offer, isNull);

      // The PC plays on: 15 s later it's elsewhere in the song.
      now = now.add(const Duration(seconds: 20));
      expect(phone.handoff.offer?.title, 'Song aaaaaaaaaa1');
    },
  );

  test('a song from the library plays from its file here', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');
    final mine = Song(
      youtubeId: 'bbbbbbbbbb2',
      title: 'Song bbbbbbbbbb2',
      author: 'Test Band',
      filePath: p.join(dir.path, 'b2.m4a'),
    );
    await File(mine.filePath).writeAsString('x');
    phone.library.add(mine);

    pc.queue.setBaseQueue([stream('bbbbbbbbbb2')]);
    await pc.handoff.reportNow();
    await phone.handoff.look();
    await phone.handoff.continueHere();
    expect(phone.player.currentFile, mine.filePath);
  });

  test('no offer while playing here, and "Not now" hides it', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');
    pc.queue.setBaseQueue([stream('aaaaaaaaaa1')]);
    await pc.handoff.reportNow();

    phone.queue.setBaseQueue([
      stream('qqqqqqqqqq7'),
    ]); // the phone plays its own
    await phone.handoff.look();
    expect(phone.handoff.offer, isNull);

    await phone.player.pause();
    expect(phone.handoff.offer?.title, 'Song aaaaaaaaaa1');
    phone.handoff.dismiss();
    expect(phone.handoff.offer, isNull);
    await phone.handoff.look();
    expect(phone.handoff.offer, isNull); // same song: still hidden

    pc.queue.setBaseQueue([stream('bbbbbbbbbb2')]);
    await pc.handoff.reportNow();
    await phone.handoff.look();
    expect(
      phone.handoff.offer?.title,
      'Song bbbbbbbbbb2',
    ); // another song: offered
  });

  test('when the other device stopped, it says so', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');
    pc.queue.setBaseQueue([stream('aaaaaaaaaa1')]);
    await pc.handoff.reportNow();
    await phone.handoff.look();
    server.states.clear();
    expect(await phone.handoff.continueHere(), 'Desk stopped playing.');
    expect(phone.player.id, isNull);
  });

  testWidgets('the card offers it and continues it', (tester) async {
    final server = FakeServer();
    late ({
      Handoff handoff,
      FakePlayer player,
      QueueStateModel queue,
      LibraryModel library,
    })
    phone;
    await tester.runAsync(() async {
      final pc = await device(server, 'pc');
      phone = await device(server, 'd1');
      pc.queue.setBaseQueue([stream('aaaaaaaaaa1')]);
      pc.player.position = const Duration(minutes: 1, seconds: 27);
      await pc.handoff.reportNow();
      await phone.handoff.look();
    });
    await tester.pumpWidget(
      ChangeNotifierProvider<Handoff?>.value(
        value: phone.handoff,
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: HandoffCard()),
        ),
      ),
    );
    expect(find.text('Playing on Desk'), findsOneWidget);
    expect(find.text('Song aaaaaaaaaa1 · 1:27'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Continue here'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(phone.player.id, 'aaaaaaaaaa1');
    expect(find.text('Playing on Desk'), findsNothing);
  });

  test('times', () {
    expect(HandoffCard.time(const Duration(seconds: 87)), '1:27');
    expect(HandoffCard.time(const Duration(hours: 1, seconds: 5)), '1:00:05');
  });
}

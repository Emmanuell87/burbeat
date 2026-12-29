// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/handoff/state/handoff.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/remote/state/remote_control.dart';
import 'package:burbeat/features/remote/state/remote_target.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'handoff_test.dart' show FakePlayer;

/// [FakePlayer] that can also be another device's remote, like the real
/// player: what it's told goes there.
class RemotePlayer extends FakePlayer {
  @override
  String? title;
  @override
  String? author;
  @override
  String? backgroundUrl;

  @override
  void controlRemotely(RemoteTarget target) {
    remote = target;
    isPlaying = false;
    notifyListeners();
  }

  @override
  void showRemote({
    required String trackId,
    required String title,
    required String author,
    String? background,
    required bool playing,
    required Duration position,
    Duration duration = Duration.zero,
    double? volume,
  }) {
    if (remote == null) return;
    id = trackId;
    currentFile = 'remote:$trackId';
    this.title = title;
    this.author = author;
    isPlaying = playing;
    this.position = position;
    this.duration = duration;
    if (volume != null) this.volume = volume;
    notifyListeners();
  }

  @override
  void stopControlling() {
    remote = null;
    isPlaying = false;
    notifyListeners();
  }

  @override
  Future<void> play() async {
    isPlaying = true;
    notifyListeners();
    remote?.play();
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    notifyListeners();
    remote?.pause();
  }

  @override
  Future<void> seek(Duration to) async {
    position = to;
    notifyListeners();
    remote?.seek(to);
  }

  @override
  Future<void> setVolume(double v) async {
    volume = v;
    remote?.setVolume(v);
  }
}

/// The PC's server, as far as remote control goes. Who asks: the PC or the
/// phone ("d1").
class FakeServer {
  final states = <String, Map<String, dynamic>>{};
  final versions = <String, int>{};
  final orders = <String, List<Map<String, dynamic>>>{};
  final open = {'pc', 'd1'};
  static const names = {'pc': 'Desk', 'd1': 'Galaxy'};

  void _bump(String device) => versions[device] = (versions[device] ?? 0) + 1;

  http.Client clientFor(String device) => MockClient((req) async {
    http.Response json(Object? body, [int status = 200]) =>
        http.Response(jsonEncode(body), status);
    final path = req.url.path;
    if (req.method == 'PUT' && path == '/now') {
      final state = jsonDecode(req.body) as Map<String, dynamic>;
      if (state['song'] == null) {
        states.remove(device);
      } else {
        states[device] = {...state, 'device': device, 'name': names[device]};
      }
      _bump(device);
      return json({'taken_by': null});
    }
    if (req.method == 'GET' && path == '/remote/devices') {
      return json([
        for (final d in open)
          {
            'id': d,
            'name': names[d],
            'kind': d == 'pc' ? 'pc' : 'phone',
            'me': d == device,
            'playing': states[d]?['playing'] == true,
            'song': states[d]?['song'],
          },
      ]);
    }
    final send = RegExp(r'^/remote/(\w+)$').firstMatch(path);
    if (req.method == 'POST' && send != null) {
      final to = send.group(1)!;
      if (!open.contains(to)) return json({'detail': 'closed'}, 404);
      (orders[to] ??= []).add({
        ...jsonDecode(req.body) as Map<String, dynamic>,
        'by': names[device],
      });
      return json({'sent': true});
    }
    final take = RegExp(r'^/now/(\w+)/take$').firstMatch(path);
    if (req.method == 'POST' && take != null) {
      final from = take.group(1)!;
      final s = states.remove(from);
      if (s == null) return json({'detail': 'no'}, 404);
      _bump(from);
      return json(s);
    }
    final now = RegExp(r'^/now/(\w+)$').firstMatch(path);
    if (req.method == 'GET' && now != null) {
      final of = now.group(1)!;
      final after = int.parse(req.url.queryParameters['after'] ?? '-1');
      // Held a moment when nothing changed, like the PC (shorter).
      for (var i = 0; i < 10 && (versions[of] ?? 0) == after; i++) {
        await Future.delayed(const Duration(milliseconds: 5));
      }
      return json({
        'v': versions[of] ?? 0,
        'open': open.contains(of),
        'state': states[of],
      });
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
    dir = await Directory.systemTemp.createTemp('burbeat_remote_');
  });

  Song stream(String id) =>
      Song.stream(youtubeId: id, title: 'Song $id', author: 'Test Band');

  final teardown = <RemoteControl>[];
  tearDown(() {
    for (final r in teardown) {
      r.dispose();
    }
    teardown.clear();
  });

  Future<
    ({
      RemoteControl remote,
      Handoff handoff,
      RemotePlayer player,
      QueueStateModel queue,
    })
  >
  device(FakeServer server, String id) async {
    final db = DatabaseService.at(p.join(dir.path, 'r${n++}.db'));
    final settings = await SettingsService.open(await db.database);
    final library = LibraryModel(settings, db: db);
    await library.load();
    final player = RemotePlayer();
    final queue = QueueStateModel(player);
    final client = server.clientFor(id);
    final handoff = Handoff(
      settings: settings,
      isOn: () => true,
      player: player,
      queue: queue,
      library: library,
      client: client,
      pause: player.pause,
    );
    final remote = RemoteControl(
      settings: settings,
      isOn: () => true,
      player: player,
      queue: queue,
      handoff: handoff,
      client: client,
      retryAfter: const Duration(milliseconds: 20),
      debounce: Duration.zero,
    );
    teardown.add(remote);
    return (remote: remote, handoff: handoff, player: player, queue: queue);
  }

  /// [device] does its orders, then tells the PC what it plays.
  Future<void> deliver(
    FakeServer server,
    String id,
    ({
      RemoteControl remote,
      Handoff handoff,
      RemotePlayer player,
      QueueStateModel queue,
    })
    d,
  ) async {
    // Orders are sent in the background: they reach the PC a moment later.
    await Future.delayed(const Duration(milliseconds: 20));
    for (final o in server.orders.remove(id) ?? const []) {
      await d.remote.obey(o);
    }
    await d.handoff.reportNow();
  }

  /// Lets [remote] see the PC's latest.
  Future<void> settle() => Future.delayed(const Duration(milliseconds: 120));

  List<String> ids(List<Song> songs) => [for (final s in songs) s.youtubeId];

  test('orders from another device are done here', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    pc.queue.setBaseQueue([
      stream('aaaaaaaaaa1'),
      stream('lclXXXXXXXX'), // imported here: not seen elsewhere
      stream('bbbbbbbbbb2'),
      stream('cccccccccc3'),
    ]);
    expect(pc.player.isPlaying, isTrue);

    await pc.remote.obey({'cmd': 'pause'});
    expect(pc.player.isPlaying, isFalse);
    await pc.remote.obey({'cmd': 'seek', 'ms': 61000});
    expect(pc.player.position, const Duration(seconds: 61));
    await pc.remote.obey({'cmd': 'shuffle', 'on': true});
    expect(pc.queue.shuffleEnabled, isTrue);
    await pc.remote.obey({'cmd': 'shuffle', 'on': false});
    await pc.remote.obey({'cmd': 'repeat', 'mode': 'one'});
    expect(pc.queue.repeatMode, RepeatMode.one);

    // The other device saw the queue without the imported song: its third
    // song is this one's fourth.
    await pc.remote.obey({'cmd': 'jump', 'index': 2});
    expect(pc.player.id, 'cccccccccc3');

    await pc.remote.obey({
      'cmd': 'add_up_next',
      'song': {'id': 'zzzzzzzzzz9', 'title': 'Up', 'author': 'A'},
    });
    expect(ids(pc.queue.upNext), ['zzzzzzzzzz9']);

    await pc.remote.obey({
      'cmd': 'load',
      'songs': [
        {'id': 'dddddddddd4', 'title': 'Four', 'author': 'A'},
        {'id': 'eeeeeeeeee5', 'title': 'Five', 'author': 'A'},
      ],
      'index': 1,
      'from': 'Gym',
      'from_kind': 'playlist',
    });
    expect(pc.player.id, 'eeeeeeeeee5');
    expect(pc.queue.playingFrom, (kind: 'playlist', name: 'Gym'));

    // A song that left the library: off the queue, and it moves on.
    await pc.remote.obey({
      'cmd': 'remove',
      'song': {'id': 'eeeeeeeeee5', 'title': 'Five', 'author': 'A'},
    });
    expect(ids(pc.queue.baseActive), ['dddddddddd4']);
    expect(pc.player.id, 'dddddddddd4');
  });

  test(
    'playing on the PC moves the music there; the phone controls it',
    () async {
      final server = FakeServer();
      final pc = await device(server, 'pc');
      final phone = await device(server, 'd1');
      phone.queue.setBaseQueue(
        [stream('aaaaaaaaaa1'), stream('bbbbbbbbbb2'), stream('cccccccccc3')],
        startAt: 1,
        from: (kind: 'playlist', name: 'Road trip'),
      );
      phone.player.position = const Duration(seconds: 87);

      final list = await phone.remote.devices();
      final desk = list.firstWhere((d) => d.isPc);
      expect(desk.name, 'Desk');
      expect(list.firstWhere((d) => d.isMe).name, 'Galaxy');
      expect(await phone.remote.playOn(desk), isNull);

      // Nothing plays on the phone; it's the PC's remote.
      expect(phone.remote.target?.name, 'Desk');
      expect(phone.player.remote, same(phone.remote));
      expect(server.states['d1'], isNull);

      // The PC continues it at the same second.
      await deliver(server, 'pc', pc);
      expect(pc.player.id, 'bbbbbbbbbb2');
      expect(pc.player.startedAt, const Duration(seconds: 87));
      expect(pc.queue.playingFrom, (kind: 'playlist', name: 'Road trip'));
      await settle();
      expect(phone.player.id, 'bbbbbbbbbb2');
      expect(phone.player.isPlaying, isTrue);
      expect(ids(phone.queue.baseActive), [
        'aaaaaaaaaa1',
        'bbbbbbbbbb2',
        'cccccccccc3',
      ]);

      // The phone's buttons play the PC.
      await phone.player.pause();
      await deliver(server, 'pc', pc);
      expect(pc.player.isPlaying, isFalse);
      phone.queue.next();
      await deliver(server, 'pc', pc);
      expect(pc.player.id, 'cccccccccc3');
      await settle();
      expect(phone.player.id, 'cccccccccc3');

      // A tap in the queue, and a song picked from a list, play there.
      phone.queue.playAt(0);
      await deliver(server, 'pc', pc);
      expect(pc.player.id, 'aaaaaaaaaa1');
      phone.queue.setBaseQueue([stream('dddddddddd4'), stream('eeeeeeeeee5')]);
      await deliver(server, 'pc', pc);
      expect(pc.player.id, 'dddddddddd4');
      expect(phone.player.remote, isNotNull); // still the remote
      await settle();
      expect(ids(phone.queue.baseActive), ['dddddddddd4', 'eeeeeeeeee5']);

      // Removed from the library on the phone while it plays on the PC:
      // the PC moves on too, at once.
      phone.queue.removeSong(phone.queue.current!);
      expect(ids(phone.queue.baseActive), ['eeeeeeeeee5']);
      await deliver(server, 'pc', pc);
      expect(pc.player.id, 'eeeeeeeeee5');
      expect(ids(pc.queue.baseActive), ['eeeeeeeeee5']);
    },
  );

  test('the PC already playing: the phone only controls it', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');
    pc.queue.setBaseQueue([stream('aaaaaaaaaa1')]);
    await pc.handoff.reportNow();
    phone.queue.setBaseQueue([stream('zzzzzzzzzz9')]);

    final desk = (await phone.remote.devices()).firstWhere((d) => d.isPc);
    expect(desk.playing, isTrue);
    await phone.remote.playOn(desk);
    expect(server.orders['pc'], isNull); // nothing moved
    await settle();
    expect(phone.player.id, 'aaaaaaaaaa1');
  });

  test('the phone drags and takes off rows of the PC\'s queue', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');
    pc.queue.setBaseQueue([
      stream('aaaaaaaaaa1'),
      stream('lclXXXXXXXX'), // imported on the PC: the phone doesn't see it
      stream('bbbbbbbbbb2'),
      stream('cccccccccc3'),
      stream('dddddddddd4'),
    ]);
    pc.queue.addToQueue(stream('xxxxxxxxxx7'));
    pc.queue.addToQueue(stream('yyyyyyyyyy8'));
    await pc.handoff.reportNow();
    final desk = (await phone.remote.devices()).firstWhere((d) => d.isPc);
    await phone.remote.playOn(desk);
    await settle();
    expect(ids(phone.queue.baseActive), [
      'aaaaaaaaaa1',
      'bbbbbbbbbb2',
      'cccccccccc3',
      'dddddddddd4',
    ]);

    // Dragged on the phone: it moves on the PC, past the song it hides.
    phone.queue.moveBase(3, 1);
    expect(ids(phone.queue.baseActive), [
      'aaaaaaaaaa1',
      'dddddddddd4',
      'bbbbbbbbbb2',
      'cccccccccc3',
    ]);
    await deliver(server, 'pc', pc);
    expect(ids(pc.queue.baseActive), [
      'aaaaaaaaaa1',
      'lclXXXXXXXX',
      'dddddddddd4',
      'bbbbbbbbbb2',
      'cccccccccc3',
    ]);

    // Taken off on the phone: off on the PC.
    phone.queue.removeBaseAt(2);
    await deliver(server, 'pc', pc);
    expect(ids(pc.queue.baseActive), [
      'aaaaaaaaaa1',
      'lclXXXXXXXX',
      'dddddddddd4',
      'cccccccccc3',
    ]);

    // Up Next too.
    phone.queue.moveUpNext(1, 0);
    await deliver(server, 'pc', pc);
    expect(ids(pc.queue.upNext), ['yyyyyyyyyy8', 'xxxxxxxxxx7']);
    phone.queue.removeUpNextAt(0);
    await deliver(server, 'pc', pc);
    expect(ids(pc.queue.upNext), ['xxxxxxxxxx7']);
    expect(pc.player.id, 'aaaaaaaaaa1'); // the music never stopped
    await settle();
    expect(ids(phone.queue.baseActive), [
      'aaaaaaaaaa1',
      'dddddddddd4',
      'cccccccccc3',
    ]);
    expect(ids(phone.queue.upNext), ['xxxxxxxxxx7']);

    // A row that isn't there any more (the queue changed): nothing moves.
    await pc.remote.obey({
      'cmd': 'queue_drop',
      'list': 'base',
      'index': 1,
      'id': 'bbbbbbbbbb2',
    });
    expect(ids(pc.queue.baseActive), hasLength(4));
  });

  test('a tap on the phone shows at once, and plays that song there', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');
    pc.queue.setBaseQueue([
      stream('aaaaaaaaaa1'),
      stream('bbbbbbbbbb2'),
      stream('cccccccccc3'),
      stream('dddddddddd4'),
    ]);
    pc.queue.addToQueue(stream('xxxxxxxxxx7'));
    await pc.handoff.reportNow();
    await phone.remote.playOn(
      (await phone.remote.devices()).firstWhere((d) => d.isPc),
    );
    await settle();

    // Up Next's, then one of the list before the PC says a word: its list
    // has the first one in by then, so the place there is another.
    phone.queue.playNowFromUpNext(0);
    expect(phone.player.id, 'xxxxxxxxxx7');
    await deliver(server, 'pc', pc);
    expect(pc.player.id, 'xxxxxxxxxx7');
    phone.queue.playAt(2);
    expect(phone.player.id, 'cccccccccc3');
    // What the PC said before doing it: not shown.
    await pc.handoff.reportNow();
    await settle();
    expect(phone.player.id, 'cccccccccc3');
    await deliver(server, 'pc', pc);
    await settle();
    expect(pc.player.id, 'cccccccccc3');
    expect(phone.player.id, 'cccccccccc3');
    expect(phone.queue.current?.youtubeId, 'cccccccccc3');
    expect(ids(phone.queue.upNext), isEmpty);

    // "Clear" clears it there.
    phone.queue.addToQueue(stream('yyyyyyyyyy8'));
    await deliver(server, 'pc', pc);
    await settle();
    expect(ids(phone.queue.upNext), ['yyyyyyyyyy8']);
    phone.queue.clearUpNext();
    expect(phone.queue.upNext, isEmpty);
    await deliver(server, 'pc', pc);
    expect(pc.queue.upNext, isEmpty);

    // It isn't there any more: nothing plays by mistake.
    await pc.remote.obey({'cmd': 'jump', 'index': 0, 'id': 'zzzzzzzzzz9'});
    expect(pc.player.id, 'cccccccccc3');
  });

  test('a report older than a drag waits; the queue doesn\'t jump', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');
    pc.queue.setBaseQueue([
      stream('aaaaaaaaaa1'),
      stream('bbbbbbbbbb2'),
      stream('cccccccccc3'),
    ]);
    await pc.handoff.reportNow();
    await phone.remote.playOn(
      (await phone.remote.devices()).firstWhere((d) => d.isPc),
    );
    await settle();

    phone.queue.moveBase(2, 1);
    // The PC says something before doing the drag (the old order).
    pc.player.position = const Duration(seconds: 30);
    await pc.handoff.reportNow();
    await settle();
    expect(ids(phone.queue.baseActive), [
      'aaaaaaaaaa1',
      'cccccccccc3',
      'bbbbbbbbbb2',
    ]);
    await deliver(server, 'pc', pc);
    await settle();
    expect(ids(phone.queue.baseActive), [
      'aaaaaaaaaa1',
      'cccccccccc3',
      'bbbbbbbbbb2',
    ]);
  });

  test('picking the phone again brings the music back', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');
    pc.queue.setBaseQueue([stream('aaaaaaaaaa1'), stream('bbbbbbbbbb2')]);
    pc.player.position = const Duration(seconds: 30);
    await pc.handoff.reportNow();
    final list = await phone.remote.devices();
    await phone.remote.playOn(list.firstWhere((d) => d.isPc));
    await settle();

    expect(await phone.remote.playOn(list.firstWhere((d) => d.isMe)), isNull);
    expect(phone.remote.target, isNull);
    expect(phone.player.remote, isNull);
    expect(phone.player.id, 'aaaaaaaaaa1');
    expect(phone.player.startedAt, const Duration(seconds: 30));
    expect(phone.player.isPlaying, isTrue);
    // The PC pauses.
    await deliver(server, 'pc', pc);
    expect(pc.player.isPlaying, isFalse);
  });

  test('the device controlled closing: it plays here again, paused', () async {
    final server = FakeServer();
    final pc = await device(server, 'pc');
    final phone = await device(server, 'd1');
    pc.queue.setBaseQueue([stream('aaaaaaaaaa1')]);
    pc.player.position = const Duration(seconds: 12);
    await pc.handoff.reportNow();
    final told = <String>[];
    phone.remote.notices.listen(told.add);
    await phone.remote.playOn(
      (await phone.remote.devices()).firstWhere((d) => d.isPc),
    );
    await settle();

    server.open.remove('pc');
    pc.player.position = const Duration(seconds: 13);
    await pc.handoff.reportNow(); // a newer state comes, closed
    await settle();
    expect(phone.remote.target, isNull);
    expect(told, ['Desk closed. Playing here.']);
    expect(phone.player.id, 'aaaaaaaaaa1');
    expect(phone.player.isPlaying, isFalse);
  });
}

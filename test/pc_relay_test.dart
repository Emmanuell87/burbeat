// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// The PC's songs on their way to the player: one download for what sounds
// and the copy that stays, and none left behind when it's skipped.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/sync/data/pc_relay.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'helpers/media_env.dart';

/// A PC that gives a song piece by piece, and notes what it's asked.
class _Pc {
  late final HttpServer server;
  final asked = <String?>[];
  int sent = 0;
  int left = 0;

  /// Between pieces of 64 KB.
  Duration pause = Duration.zero;
  bool cutShort = false;
  late Uint8List song;

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) async {
      final range = r.headers.value('range');
      asked.add(range);
      final from = range == null
          ? 0
          : int.parse(range.split(RegExp('[=-]'))[1]);
      r.response
        ..statusCode = range == null ? 200 : 206
        ..contentLength = song.length - from
        ..headers.set('content-type', 'audio/ogg');
      if (range != null) {
        r.response.headers.set(
          'content-range',
          'bytes $from-${song.length - 1}/${song.length}',
        );
      }
      final socket = await r.response.detachSocket();
      var gone = false;
      socket.listen(
        (_) {},
        onDone: () => gone = true,
        onError: (_) => gone = true,
      );
      unawaited(socket.done.then((_) {}, onError: (_) => gone = true));
      try {
        for (var at = from; at < song.length && !gone; at += 65536) {
          if (cutShort && at > song.length ~/ 2) break;
          final end = at + 65536 > song.length ? song.length : at + 65536;
          socket.add(Uint8List.sublistView(song, at, end));
          await socket.flush();
          sent += end - at;
          await Future<void>.delayed(pause);
        }
        if (gone) left++;
        await socket.close();
      } catch (_) {
        left++;
      }
      socket.destroy();
    });
  }

  String get url => 'http://127.0.0.1:${server.port}/library/audio/x?key=k';
}

void main() {
  late Directory dir;
  late _Pc pc;
  late PcRelay relay;
  late http.Client client;
  late bool mayKeep;
  final kept = <String, File>{};

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('burbeat_relay_');
    pc = _Pc()
      ..song = Uint8List.fromList([
        for (var i = 0; i < 1500000; i++) (i * 31 + i ~/ 997) & 255,
      ]);
    await pc.start();
    kept.clear();
    mayKeep = true;
    client = http.Client();
    relay = PcRelay(
      client: client,
      dir: () async => dir,
      kept: (id) => kept[id],
      mayKeep: () => mayKeep,
      onKept: (id, file) async => kept[id] = file,
      grace: const Duration(milliseconds: 200),
    );
    await relay.start();
  });

  tearDown(() async {
    await relay.close();
    client.close();
    await pc.server.close(force: true);
    await dir.delete(recursive: true);
  });

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue);
  }

  Future<http.Response> get(String url, [String? range]) =>
      http.get(Uri.parse(url), headers: {if (range != null) 'range': range});

  test('heard and kept with one download; then from the copy', () async {
    pc.pause = const Duration(milliseconds: 5);
    final url = relay.urlFor('song001', pc.url)!;
    expect(relay.urlFor('song001', pc.url), url);
    expect(relay.isMine(Uri.parse(url)), isTrue);
    expect(relay.isMine(Uri.parse(pc.url)), isFalse);

    final whole = await get(url, 'bytes=0-');
    expect(whole.statusCode, 206);
    expect(whole.headers['content-range'], 'bytes 0-1499999/1500000');
    expect(whole.headers['content-type'], 'audio/ogg');
    expect(whole.bodyBytes, pc.song);
    await until(() => kept.containsKey('song001'));
    expect(kept['song001']!.readAsBytesSync(), pc.song);
    expect(p.dirname(kept['song001']!.path), dir.path);
    expect(PcRelay.partsOf(dir).listSync(), isEmpty);

    // Jumping inside it, with the PC gone.
    await pc.server.close(force: true);
    final part = await get(url, 'bytes=700000-700009');
    expect(part.statusCode, 206);
    expect(part.bodyBytes, pc.song.sublist(700000, 700010));
    expect((await get(url)).bodyBytes, pc.song);
    expect((await get(url, 'bytes=9999999-')).statusCode, 416);
    expect(pc.asked, [null]); // once
  });

  test('skipped: the rest isn\'t fetched, nothing stays', () async {
    pc.pause = const Duration(milliseconds: 100);
    final url = relay.urlFor('song001', pc.url)!;
    final player = HttpClient();
    final answer = await (await player.getUrl(Uri.parse(url))).close();
    final some = Completer<void>();
    final reading = answer.listen((_) {
      if (!some.isCompleted) some.complete();
    }, onError: (_) {});
    await some.future;
    await reading.cancel();
    player.close(force: true);
    await until(() => pc.left == 1);
    expect(pc.sent, lessThan(pc.song.length ~/ 2));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(kept, isEmpty);
    expect(dir.listSync().whereType<File>(), isEmpty);

    // Picked again later: whole, and kept.
    pc.pause = Duration.zero;
    expect((await get(url)).bodyBytes, pc.song);
    await until(() => kept.containsKey('song001'));
  });

  test('a jump ahead of what\'s here comes from the PC at once', () async {
    pc.pause = const Duration(milliseconds: 100);
    final url = relay.urlFor('song001', pc.url)!;
    final whole = get(url, 'bytes=0-');
    await until(() => pc.sent > 0);
    final since = Stopwatch()..start();
    final end = await get(url, 'bytes=1499000-');
    expect(end.statusCode, 206);
    expect(end.bodyBytes, pc.song.sublist(1499000));
    expect(since.elapsed, lessThan(const Duration(seconds: 1)));
    expect((await whole).bodyBytes, pc.song);
    expect(pc.asked, [null, 'bytes=1499000-']);
    await until(() => kept.containsKey('song001'));
  });

  test('without copies in Settings it only passes through', () async {
    mayKeep = false;
    final url = relay.urlFor('song001', pc.url)!;
    final r = await get(url, 'bytes=0-');
    expect(r.statusCode, 206);
    expect(r.bodyBytes, pc.song);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(kept, isEmpty);
    expect(pc.asked, ['bytes=0-']);
  });

  test('cut short or the PC off: no copy, and it\'s told', () async {
    pc.cutShort = true;
    final url = relay.urlFor('song001', pc.url)!;
    await expectLater(get(url), throwsA(isA<http.ClientException>()));
    expect(kept, isEmpty);
    await pc.server.close(force: true);
    await until(() => dir.listSync().whereType<File>().isEmpty);
    expect((await get(url)).statusCode, 502);
  });

  group('with the real player', skip: MediaEnv.skipReason, () {
    late MediaEnv env;
    late PlayerStateModel player;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      HttpOverrides.global = null; // the test's own would answer 400
      env = await MediaEnv.create({'tone': 30});
    });
    tearDownAll(() => env.dispose());
    setUp(() {
      player = PlayerStateModel();
      pc.song = File(env.files['tone']!.path).readAsBytesSync();
    });
    tearDown(() => player.dispose());

    void open(String url) => player.openTrack(
      filePath: url,
      title: 'Tone',
      author: 'test',
      trackId: 'song001',
    );

    test('it sounds, jumps, and the copy is the PC\'s file', () async {
      open(relay.urlFor('song001', pc.url)!);
      await until(() => player.position > const Duration(milliseconds: 500));
      expect(player.duration.inSeconds, closeTo(30, 1));
      await until(() => kept.containsKey('song001'));
      expect(kept['song001']!.readAsBytesSync(), pc.song);
      await player.player.seek(const Duration(seconds: 20));
      await until(() => player.position > const Duration(seconds: 20));
      expect(pc.asked.where((r) => r == null).length, 1);
    });

    test('another song before it\'s all here: it stops coming', () async {
      // Longer than what the player reads at once.
      pc
        ..song = Uint8List.fromList([...pc.song, ...Uint8List(8000000)])
        ..pause = const Duration(milliseconds: 60);
      open(relay.urlFor('song001', pc.url)!);
      await until(() => pc.sent > 0);
      player.openTrack(
        filePath: env.files['tone']!.path,
        title: 'Here',
        author: 'test',
        trackId: 'here001',
      );
      await until(() => pc.left > 0);
      expect(pc.sent, lessThan(pc.song.length ~/ 2));
      expect(kept, isEmpty);
    });
  });

  test('another app that doesn\'t know the address gets nothing', () async {
    final url = Uri.parse(relay.urlFor('song001', pc.url)!);
    final guess = url.replace(pathSegments: ['0' * 32, 'song001']);
    expect((await http.get(guess)).statusCode, 404);
    expect(pc.asked, isEmpty);
  });
}

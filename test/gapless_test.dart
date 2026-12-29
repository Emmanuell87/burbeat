// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Gapless: the next song waits in the player, so one goes into the next
// with no gap, each at its own gain, start and end; the queue follows. With
// the real player (media_kit / libmpv).

import 'dart:async';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

import 'helpers/media_env.dart';

void main() {
  final skip = MediaEnv.skipReason;
  late MediaEnv env;
  late PlayerStateModel player;
  late QueueStateModel queue;
  late Map<String, double> gains;
  late Map<String, ({double start, double? end})> ends;

  Song song(String id) => Song(
    youtubeId: id,
    title: id,
    author: 'test',
    filePath: env.files[id]!.path,
    duration: 4,
  );

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    env = await MediaEnv.create({
      'gapless_a': 3,
      'gapless_b': 4,
      'gapless_c': 3,
    });
  });

  tearDownAll(() async {
    if (skip != null) return;
    await env.dispose();
  });

  setUp(() async {
    if (skip != null) return;
    player = PlayerStateModel();
    queue = QueueStateModel(player);
    player.attachQueue(queue);
    gains = {};
    ends = {};
    player
      ..gainFor = ((id) => gains[id] ?? 0)
      ..soundEndsFor = ((id) => ends[id]);
    await (player.player.platform as NativePlayer).setProperty(
      'gapless-audio',
      'yes',
    );
  });

  tearDown(() {
    if (skip != null) return;
    player.dispose();
  });

  NativePlayer native() => player.player.platform as NativePlayer;

  Future<void> until(bool Function() done, {int seconds = 10}) async {
    for (var i = 0; i < seconds * 20 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  /// Waits until mpv's [name] satisfies [ok]; its last value.
  Future<String> prop(String name, bool Function(String) ok) async {
    var v = '';
    for (var i = 0; i < 200; i++) {
      v = await native().getProperty(name);
      if (ok(v)) break;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return v;
  }

  /// mpv's [name] as a number (empty for a moment while a file loads).
  Future<double> num(String name) async =>
      double.parse(await prop(name, (v) => double.tryParse(v) != null));

  test(
    'the next song follows by itself, at its own gain and start; the '
    'queue goes with it',
    () async {
      gains['gapless_b'] = -6;
      ends['gapless_b'] = (start: 1.0, end: 3.5);
      queue.setBaseQueue([
        song('gapless_a'),
        song('gapless_b'),
        song('gapless_c'),
      ]);
      // gapless_b waits after gapless_a in mpv.
      expect(await prop('playlist-count', (v) => v == '2'), '2');

      await until(() => queue.current?.youtubeId == 'gapless_b');
      expect(player.id, 'gapless_b');
      expect(player.isLoading, isFalse);
      expect(
        await prop('path', (v) => v.endsWith('gapless_b.m4a')),
        endsWith('gapless_b.m4a'),
      );
      expect(await num('replaygain-fallback'), -6);
      expect(await num('time-pos'), greaterThan(0.9));
      await until(() => player.duration > const Duration(seconds: 3));
      expect(player.duration, greaterThan(const Duration(seconds: 3)));

      // On to gapless_c the same way, at its own gain (none), from the top.
      await until(() => queue.current?.youtubeId == 'gapless_c', seconds: 8);
      expect(player.id, 'gapless_c');
      expect(
        await prop('path', (v) => v.endsWith('gapless_c.m4a')),
        endsWith('gapless_c.m4a'),
      );
      expect(await num('replaygain-fallback'), 0);
      expect(await num('time-pos'), lessThan(2.0));
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 40)),
  );

  test(
    'the queue changes: what waits changes with it; repeat one: '
    'nothing waits',
    () async {
      queue.setBaseQueue([
        song('gapless_b'),
        song('gapless_a'),
        song('gapless_c'),
      ]);
      expect(await prop('playlist-count', (v) => v == '2'), '2');
      queue.moveBase(2, 1); // gapless_c now next
      expect(
        await prop('playlist/1/filename', (v) => v.endsWith('gapless_c.m4a')),
        endsWith('gapless_c.m4a'),
      );
      expect(await num('playlist-count'), 2);

      queue.setRepeat(RepeatMode.one);
      expect(await prop('playlist-count', (v) => v == '1'), '1');

      queue.setRepeat(RepeatMode.off);
      await until(() => queue.current?.youtubeId != 'gapless_b', seconds: 8);
      expect(queue.current?.youtubeId, 'gapless_c');
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 40)),
  );
}

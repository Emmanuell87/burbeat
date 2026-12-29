// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// The silence at a song's ends is skipped: it starts where its sound does
// and is over where it stops, so the next one plays. With the real player
// (media_kit / libmpv).

import 'dart:async';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/media_env.dart';

void main() {
  final skip = MediaEnv.skipReason;
  late MediaEnv env;
  late PlayerStateModel player;
  late QueueStateModel queue;
  late Map<String, ({double start, double? end})> ends;

  Song here(String id) => Song(
    youtubeId: id,
    title: id,
    author: 'test',
    filePath: env.files[id]!.path,
    duration: 12,
  );

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    env = await MediaEnv.create({'quiet_a': 12, 'quiet_b': 12});
  });

  tearDownAll(() async {
    if (skip != null) return;
    await env.dispose();
  });

  setUp(() {
    if (skip != null) return;
    player = PlayerStateModel();
    queue = QueueStateModel(player);
    player.attachQueue(queue);
    ends = {};
    player.soundEndsFor = (id) => ends[id];
  });

  tearDown(() {
    if (skip != null) return;
    player.dispose();
  });

  Future<void> until(bool Function() done, {int seconds = 8}) async {
    for (var i = 0; i < seconds * 20 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  test(
    'starts at its sound and ends where it stops; the next one '
    'plays it all',
    () async {
      ends['quiet_a'] = (start: 3.0, end: 5.0);
      queue.setBaseQueue([here('quiet_a'), here('quiet_b')]);
      final watch = Stopwatch()..start();
      await until(() => player.position > Duration.zero);
      expect(player.position, greaterThan(const Duration(milliseconds: 2900)));

      await until(() => queue.current?.youtubeId == 'quiet_b');
      expect(queue.current?.youtubeId, 'quiet_b');
      // Two seconds of it, not twelve.
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));

      // quiet_b has no ends: from the top (a second in, not four).
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      expect(player.position, lessThan(const Duration(milliseconds: 2800)));
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 40)),
  );

  test(
    'chosen while another plays: it still stops where its sound does',
    () async {
      // media_kit puts mpv's start and end back to none as the song before
      // closes: they go with the song opened, not before it.
      ends['quiet_a'] = (start: 3.0, end: 5.0);
      queue.setBaseQueue([here('quiet_b'), here('quiet_a')]);
      await until(() => player.position > const Duration(milliseconds: 500));
      queue.playAt(1);
      await until(() => queue.current?.youtubeId == 'quiet_a');
      final watch = Stopwatch()..start();
      await until(() => player.position > Duration.zero);
      expect(player.position, greaterThan(const Duration(milliseconds: 2900)));
      await until(
        () => player.isPlaying == false || watch.elapsed.inSeconds > 6,
      );
      // Over at 5 s (the end of the queue): two seconds, not nine.
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 40)),
  );

  test(
    'measured while it plays: it jumps to the sound',
    () async {
      queue.setBaseQueue([here('quiet_a')]);
      await until(() => player.position > Duration.zero);
      expect(player.position, lessThan(const Duration(seconds: 2)));
      ends['quiet_a'] = (start: 6.0, end: null);
      player.refreshEnds();
      await until(() => player.position > const Duration(seconds: 5));
      expect(player.position, greaterThan(const Duration(seconds: 5)));
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 40)),
  );
}

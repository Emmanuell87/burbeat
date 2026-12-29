// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Songs that need the PC while it isn't answering (Tailscale off on the
// phone): not opened when picked, skipped on the way forward, and one that
// gives no sound in a few seconds is skipped once the PC is found out of
// reach. With the real player (media_kit / libmpv).

import 'dart:io';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/media_env.dart';

const _soon = Duration(milliseconds: 500);

void main() {
  final skip = MediaEnv.skipReason;
  late MediaEnv env;
  late ServerSocket silent;
  final held = <Socket>[];
  late PlayerStateModel player;
  late QueueStateModel queue;
  late Set<String> away;
  late List<String> told;

  Song here(String id) => Song(
    youtubeId: id,
    title: id,
    author: 'test',
    filePath: env.files[id]!.path,
    duration: 30,
  );

  /// A song from the PC (an address that takes the call and never answers).
  Song fromPc(String id) => Song(
    youtubeId: id,
    title: id,
    author: 'test',
    filePath: 'http://127.0.0.1:${silent.port}/library/audio/$id',
    duration: 30,
  );

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    env = await MediaEnv.create({'here_a': 30, 'here_b': 30});
    silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    silent.listen(held.add);
  });

  tearDownAll(() async {
    if (skip != null) return;
    for (final s in held) {
      s.destroy();
    }
    await silent.close();
    await env.dispose();
  });

  setUp(() {
    if (skip != null) return;
    player = PlayerStateModel();
    queue = QueueStateModel(player);
    player.attachQueue(queue);
    away = {};
    told = [];
    queue
      ..outOfReach = ((s) => away.contains(s.youtubeId))
      ..onOutOfReach = (s, {required skipped}) =>
          told.add('${skipped ? 'skipped' : 'refused'} ${s.youtubeId}');
  });

  tearDown(() {
    if (skip != null) return;
    player.dispose();
  });

  test('a song out of reach that\'s picked isn\'t opened', () {
    away.add('pcsong1');
    queue.setBaseQueue([fromPc('pcsong1'), here('here_a')]);
    expect(queue.current, isNull);
    expect(player.id, isNull);
    expect(told, ['refused pcsong1']);

    queue.setBaseQueue([here('here_a'), fromPc('pcsong1')]);
    queue.playAt(1);
    expect(queue.current?.youtubeId, 'here_a');
    expect(told, ['refused pcsong1', 'refused pcsong1']);
  }, skip: skip);

  test('going forward skips it, told once', () {
    away.addAll({'pcsong1', 'pcsong2'});
    queue.setBaseQueue([
      here('here_a'),
      fromPc('pcsong1'),
      fromPc('pcsong2'),
      here('here_b'),
    ]);
    queue.next(userInitiated: false);
    expect(queue.current?.youtubeId, 'here_b');
    expect(player.id, 'here_b');
    expect(told, ['skipped pcsong1']);
  }, skip: skip);

  test('none left to play: stays on it, paused', () async {
    away.add('pcsong1');
    queue.setBaseQueue([here('here_a'), fromPc('pcsong1')]);
    queue.next(userInitiated: false);
    expect(queue.current?.youtubeId, 'pcsong1');
    expect(player.id, 'pcsong1');
    expect(player.waitingForSound, isFalse); // not asked to play
    expect(told, ['skipped pcsong1']);
  }, skip: skip);

  test('no sound in a few seconds and the PC away: on to the next', () async {
    player
      ..slowStart = const Duration(milliseconds: 800)
      ..onSlowStart = (id, _) {
        away.add(id); // the app asks the PC; here it didn't answer
        queue.skipOutOfReach(id);
      };
    queue.setBaseQueue([fromPc('pcsong1'), here('here_a')]);
    expect(player.id, 'pcsong1');
    final end = DateTime.now().add(const Duration(seconds: 5));
    while (player.id != 'here_a' && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(player.id, 'here_a');
    expect(told, ['skipped pcsong1']);
  }, skip: skip);

  test('no sound from the PC, but it can be heard without it: the same song, '
      'from there', () async {
    var pcAnswers = true;
    final media = queue.mediaFor;
    queue.mediaFor = (s) => s.youtubeId == 'pcsong1' && !pcAnswers
        ? media(here('here_a'))
        : media(s);
    player
      ..slowStart = const Duration(milliseconds: 800)
      ..onSlowStart = (id, _) {
        pcAnswers = false;
        queue.openAgain(id);
      };
    queue.setBaseQueue([fromPc('pcsong1'), here('here_b')]);
    final end = DateTime.now().add(const Duration(seconds: 6));
    while ((player.waitingForSound || pcAnswers) &&
        DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(player.id, 'pcsong1');
    expect(queue.current?.youtubeId, 'pcsong1');
    expect(player.waitingForSound, isFalse); // it sounds
    expect(player.isPlaying, isTrue);
    expect(told, isEmpty);
    queue.openAgain('here_b'); // not the current one: nothing
    expect(player.id, 'pcsong1');
  }, skip: skip);

  test('one that can be heard without the PC is checked sooner', () async {
    final slow = <String>[];
    final since = Stopwatch()..start();
    player
      ..slowStart = const Duration(seconds: 8)
      ..slowStartFor = ((file) =>
          file.contains('/library/audio/pcsong') ? _soon : null)
      ..onSlowStart = (id, _) => slow.add(id);
    queue.setBaseQueue([fromPc('pcsong1'), fromPc('another1')]);
    await Future.doWhile(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return slow.isEmpty && since.elapsed < const Duration(seconds: 4);
    });
    expect(slow, ['pcsong1']);
    // The rest keep the usual time.
    queue.playAt(1);
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(slow, ['pcsong1']);
  }, skip: skip);

  test('the song before, playing or paused as the next one opens, isn\'t '
      'taken for it', () async {
    final slow = <String>[];
    player
      ..slowStart = const Duration(milliseconds: 500)
      ..onSlowStart = (id, _) => slow.add(id);
    for (var round = 1; round <= 4; round++) {
      queue.setBaseQueue([here('here_a'), fromPc('pcsong$round')]);
      final end = DateTime.now().add(const Duration(seconds: 5));
      while (player.position < const Duration(milliseconds: 400) &&
          DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 7));
      }
      if (round.isEven) {
        await player.player.pause();
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      queue.playAt(1);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      expect(player.position, Duration.zero, reason: 'round $round');
      expect(slow, hasLength(round), reason: 'round $round');
    }
  }, skip: skip);

  test('a song from the network that sounds in time isn\'t touched', () async {
    var slow = 0;
    player
      ..slowStart = const Duration(milliseconds: 800)
      ..onSlowStart = (_, _) => slow++;
    queue.setBaseQueue([here('here_a')]);
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(slow, 0); // a file here: never checked
    expect(told, isEmpty);
  }, skip: skip);
}

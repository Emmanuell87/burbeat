// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Which queue actions expand the player view. Changing tracks (next /
// previous, media keys, auto-advance) must keep the view as it is; picking a
// song from a list expands it only when nothing was loaded yet.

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
  late List<Song> songs;

  // Queue transport is paced; wait past one step so the next tap is applied.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 500));

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    env = await MediaEnv.create({'view_a': 21, 'view_b': 34, 'view_c': 47});
    songs = [
      for (final id in ['view_a', 'view_b', 'view_c'])
        Song(
          youtubeId: id,
          title: id,
          author: 'test',
          filePath: env.files[id]!.path,
        ),
    ];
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
  });

  tearDown(() {
    if (skip != null) return;
    queue.dispose();
    player.dispose();
  });

  test('picking a song with nothing loaded opens the player', () async {
    expect(player.isMinimized, isTrue);
    queue.setBaseQueue(songs, startAt: 0);
    expect(player.isMinimized, isFalse);
  }, skip: skip);

  test('picking a song keeps a minimized player minimized', () async {
    queue.setBaseQueue(songs, startAt: 0);
    player.toggleMinimized(); // user minimizes the player
    queue.setBaseQueue(songs, startAt: 2);
    expect(player.id, 'view_c');
    expect(player.isMinimized, isTrue);
  }, skip: skip);

  test(
    'tapping a song in the queue keeps a minimized player minimized',
    () async {
      queue.setBaseQueue(songs, startAt: 0);
      player.toggleMinimized();
      queue.playAt(2);
      expect(player.id, 'view_c');
      expect(player.isMinimized, isTrue);

      queue.enqueueUpNext(songs[0]);
      queue.playNowFromUpNext(0);
      expect(player.id, 'view_a');
      expect(player.isMinimized, isTrue);
    },
    skip: skip,
  );

  test('picking a song keeps an open player open', () async {
    queue.setBaseQueue(songs, startAt: 0);
    queue.setBaseQueue(songs, startAt: 1);
    expect(player.id, 'view_b');
    expect(player.isMinimized, isFalse);
  }, skip: skip);

  test('next / previous keep a closed player closed', () async {
    queue.setBaseQueue(songs, startAt: 0);
    player.toggleMinimized(); // user closes the player
    expect(player.isMinimized, isTrue);

    queue.next();
    await settle();
    expect(player.id, 'view_b');
    expect(player.isMinimized, isTrue, reason: 'next opened the player');

    queue.previous();
    await settle();
    expect(player.id, 'view_a');
    expect(player.isMinimized, isTrue, reason: 'previous opened the player');
  }, skip: skip);

  test('next / previous keep an open player open', () async {
    queue.setBaseQueue(songs, startAt: 0);
    expect(player.isMinimized, isFalse);

    queue.next();
    await settle();
    expect(player.isMinimized, isFalse);
    queue.previous();
    await settle();
    expect(player.isMinimized, isFalse);
  }, skip: skip);

  test('add to queue while playing appends to Up Next only', () async {
    queue.setBaseQueue(songs, startAt: 0);
    player.toggleMinimized();

    queue.addToQueue(songs[2]);
    expect(player.id, 'view_a', reason: 'current track must not change');
    expect(queue.upNext.map((s) => s.youtubeId), ['view_c']);
    expect(player.isMinimized, isTrue);

    queue.addToQueue(songs[1]);
    expect(queue.upNext.map((s) => s.youtubeId), ['view_c', 'view_b']);

    queue.next();
    await settle();
    expect(player.id, 'view_c', reason: 'Up Next plays before the base queue');
  }, skip: skip);

  test('play next goes to the front of Up Next', () async {
    queue.setBaseQueue(songs, startAt: 0);
    queue.addToQueue(songs[1]);
    queue.playNext(songs[2]);
    expect(player.id, 'view_a', reason: 'current track must not change');
    expect(queue.upNext.map((s) => s.youtubeId), ['view_c', 'view_b']);

    queue.next();
    await settle();
    expect(player.id, 'view_c');
  }, skip: skip);

  test('play next with nothing loaded starts playing it', () async {
    queue.playNext(songs[2]);
    expect(player.id, 'view_c');
    expect(queue.upNext, isEmpty);
    expect(player.isMinimized, isTrue);
  }, skip: skip);

  test('add to queue with nothing loaded starts playing it', () async {
    expect(queue.current, isNull);
    queue.addToQueue(songs[1]);
    expect(player.id, 'view_b');
    expect(queue.upNext, isEmpty);
    expect(player.isMinimized, isTrue, reason: 'queueing must not expand');
  }, skip: skip);

  test('auto-advance at the end of a track keeps the player closed', () async {
    queue.setBaseQueue(songs, startAt: 0);
    player.toggleMinimized();

    queue.handlePlaybackCompleted();
    expect(player.id, 'view_b');
    expect(player.isMinimized, isTrue);
  }, skip: skip);
}

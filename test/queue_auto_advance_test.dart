// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Auto-advance tests, run against the real player (media_kit / libmpv) with
// generated silent audio files.
//
// An older build advanced the queue twice when a song ended (the system
// media handler and PlayerStateModel both reacted to the completion), so
// songs went by two at a time. Only PlayerStateModel advances now.

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/data/audio/media_kit_audio_handler.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/media_env.dart';

void main() {
  final skip = MediaEnv.skipReason;
  late MediaEnv env;
  late PlayerStateModel player;
  late QueueStateModel queue;
  late MediaKitAudioHandler handler;
  late List<String> opened;
  late bool started;

  Song song(String id) => Song(
    youtubeId: id,
    title: id,
    author: 'test',
    filePath: env.files[id]!.path,
    duration: env.files[id]!.length.inSeconds,
  );

  /// Waits until [id] is the track open in the player.
  Future<void> waitFor(
    String id, {
    Duration within = const Duration(seconds: 15),
  }) async {
    final end = DateTime.now().add(within);
    while (player.id != id) {
      if (DateTime.now().isAfter(end)) {
        fail('$id never opened; opened so far: $opened');
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    // The first one ends quickly; the others outlast each test.
    env = await MediaEnv.create({
      'short_song': 2,
      'long_song_a': 30,
      'long_song_b': 30,
    });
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
    // Same wiring as main.dart: the system media handler listens to the
    // same player and queue.
    handler = MediaKitAudioHandler(player.player, queue);
    opened = [];
    started = false;
    String? last;
    player.addListener(() {
      final id = player.id;
      if (id != null && id != last) opened.add(id);
      last = id;
    });
  });

  tearDown(() async {
    if (skip != null) return;
    await handler.stop();
    queue.dispose();
    player.dispose();
  });

  test(
    'a song that ends advances the queue by exactly one',
    () async {
      queue.setBaseQueue([
        song('short_song'),
        song('long_song_a'),
        song('long_song_b'),
      ]);
      await waitFor('long_song_a');
      // Leave time for a second, late advance to show up.
      await Future<void>.delayed(const Duration(seconds: 3));

      expect(
        queue.current?.youtubeId,
        'long_song_a',
        reason: 'opened: $opened',
      );
      expect(opened, ['short_song', 'long_song_a']);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'sleep timer at end of track loads the next song paused',
    () async {
      queue.setBaseQueue([
        song('short_song'),
        song('long_song_a'),
        song('long_song_b'),
      ]);
      await waitFor('short_song');
      player.setSleepAtTrackEnd();

      await waitFor('long_song_a');
      await Future<void>.delayed(const Duration(seconds: 2));

      expect(player.isPlaying, isFalse, reason: 'should stay paused');
      expect(player.sleepAtTrackEnd, isFalse, reason: 'used once');
      expect(opened, ['short_song', 'long_song_a']);

      // Play picks up from the song that was loaded.
      await player.player.play();
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(player.isPlaying, isTrue);
      expect(queue.current?.youtubeId, 'long_song_a');
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  /// The queue has ended: its last song is at the start, paused.
  Future<void> ended(String id) async {
    await waitFor(id);
    for (var i = 0; i < 200 && !(started && !player.isPlaying); i++) {
      started |= player.position > const Duration(milliseconds: 500);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(player.id, id, reason: 'it stays loaded');
    expect(player.isPlaying, isFalse);
    expect(player.position, Duration.zero);
    expect(player.duration, greaterThan(Duration.zero));
  }

  test(
    'at the end of the queue the last song stays, and plays again',
    () async {
      queue.setBaseQueue([song('short_song')]);
      expect(player.isMinimized, isFalse);
      await ended('short_song');
      expect(player.isMinimized, isFalse, reason: 'the open player stays');
      expect(queue.current?.youtubeId, 'short_song');

      await player.play();
      await Future<void>.delayed(const Duration(milliseconds: 900));
      expect(player.isPlaying, isTrue);
      expect(player.position, greaterThan(const Duration(milliseconds: 300)));
      expect(player.position, lessThan(const Duration(seconds: 2)));
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'songs that come just after the queue ended go on with it',
    () async {
      queue.setBaseQueue([song('short_song')]);
      await ended('short_song');
      queue.appendToBase([song('long_song_a')], from: null);
      await waitFor('long_song_a');
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(player.isPlaying, isTrue);
      expect(opened, ['short_song', 'long_song_a']);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'the queue ended by the sleep timer: more songs don\'t start it',
    () async {
      queue.setBaseQueue([song('short_song')]);
      player.setSleepAtTrackEnd();
      await ended('short_song');
      queue.appendToBase([song('long_song_a')], from: null);
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(player.id, 'short_song');
      expect(player.isPlaying, isFalse);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test('with its only song deleted, the open player closes', () async {
    final only = song('long_song_a');
    queue.setBaseQueue([only]);
    expect(player.isMinimized, isFalse);
    queue.removeSong(only);
    expect(player.currentFile, isNull);
    expect(player.isMinimized, isTrue);
  }, skip: skip);

  test(
    'next from the notification skips exactly one song',
    () async {
      queue.setBaseQueue([
        song('long_song_a'),
        song('long_song_b'),
        song('short_song'),
      ]);
      await waitFor('long_song_a');

      await handler.skipToNext();
      await waitFor('long_song_b');
      await Future<void>.delayed(const Duration(seconds: 2));

      expect(
        queue.current?.youtubeId,
        'long_song_b',
        reason: 'opened: $opened',
      );
      expect(opened, ['long_song_a', 'long_song_b']);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 1)),
  );
}

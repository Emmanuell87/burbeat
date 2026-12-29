// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// The app closed with a song past where its sound stops (skip silence
// came later, or the slider was dragged there), and opens again: the screen
// and the player must hold the same song. It used to show the song while
// the player sat at the end of the next one (stuck at 3:22, 2026-12-24).
// With the real player (media_kit / libmpv).

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/media_env.dart';

void main() {
  final skip = MediaEnv.skipReason;
  late MediaEnv env;
  late SettingsService settings;
  late PlayerStateModel player;
  late QueueStateModel queue;

  Song song(String id, int seconds) => Song(
    youtubeId: id,
    title: id,
    author: 'test',
    filePath: env.files[id]!.path,
    duration: seconds,
  );

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_past_end_');
    settings = await SettingsService.open(
      await DatabaseService.at(p.join(dir.path, 'r.db')).database,
    );
    env = await MediaEnv.create({'long_song': 20, 'short_song': 6});
  });

  tearDownAll(() async {
    if (skip != null) return;
    await env.dispose();
  });

  Future<String> loaded() async {
    final native = player.player.platform as NativePlayer;
    return p.basenameWithoutExtension(await native.getProperty('path'));
  }

  PlayerStateModel open() {
    final p = PlayerStateModel(settings: settings);
    queue = QueueStateModel(p, settings: settings);
    return p
      ..attachQueue(queue)
      ..soundEndsFor = (id) => id == 'long_song' ? (start: 0, end: 15) : null;
  }

  /// Plays the queue once, closes, and opens the app again at [atMs].
  Future<void> reopen({required int atMs}) async {
    final before = open();
    queue.setBaseQueue([song('long_song', 20), song('short_song', 6)]);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await before.pause();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    before.dispose();
    await settings.setLastPositionMs(atMs);
    player = open();
    await queue.restoreLastSession(
      find: (id) => song(id, id == 'long_song' ? 20 : 6),
    );
    expect(player.id, 'long_song');
    await Future<void>.delayed(const Duration(seconds: 3));
  }

  test(
    'past its sound: the same song on the screen and in the player, '
    'paused',
    () async {
      await reopen(atMs: 18000);
      addTearDown(() => player.dispose());
      final file = await loaded();
      printOnFailure(
        'screen ${player.id}, player $file, at ${player.position}, '
        'playing ${player.isPlaying}',
      );
      expect(file, player.id);
      expect(player.id, 'long_song');
      expect(player.isPlaying, isFalse);
      // It plays from there, or on to the next: never stuck.
      await player.playOrPause();
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      expect(await loaded(), player.id);
      expect(player.isPlaying, isTrue);
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 40)),
  );

  test(
    'paused, dragged past its sound: still the same song',
    () async {
      await reopen(atMs: 0);
      addTearDown(() => player.dispose());
      await player.seek(const Duration(seconds: 18));
      await Future<void>.delayed(const Duration(seconds: 3));
      printOnFailure('screen ${player.id}, player ${await loaded()}');
      expect(await loaded(), player.id);
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 40)),
  );

  test(
    'the player goes on by itself, untold: the screen follows',
    () async {
      await reopen(atMs: 0);
      addTearDown(() => player.dispose());
      // Straight to mpv, past the app's own limit.
      await player.player.seek(const Duration(seconds: 18));
      await Future<void>.delayed(const Duration(milliseconds: 3500));
      expect(await loaded(), 'short_song');
      expect(player.id, 'short_song');
      expect(queue.current?.youtubeId, 'short_song');
      expect(player.isPlaying, isFalse);
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 40)),
  );

  test(
    'measured late, already past its sound: still the same song',
    () async {
      await reopen(atMs: 0);
      addTearDown(() => player.dispose());
      player.soundEndsFor = (_) => null;
      player.refreshEnds();
      await player.seek(const Duration(seconds: 18));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(player.position, greaterThan(const Duration(seconds: 17)));
      player.soundEndsFor = (id) =>
          id == 'long_song' ? (start: 0, end: 15) : null;
      player.refreshEnds();
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      expect(player.id, 'long_song');
      expect(await loaded(), 'long_song');
      expect(player.position, lessThan(const Duration(seconds: 15)));
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 40)),
  );
}

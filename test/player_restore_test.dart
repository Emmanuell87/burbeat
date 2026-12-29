// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Restoring the last session at launch (the app shows nothing until it's
// done): with the real player (media_kit / libmpv).
//
// It used to wait for the song to load to seek to where it was, up to 10 s:
// with the last song from the PC and the PC out of reach (Tailscale off),
// the phone showed a blank screen for 11 s.

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/media_env.dart';

void main() {
  final skip = MediaEnv.skipReason;
  late MediaEnv env;
  late SettingsService settings;
  late ServerSocket silent;
  final held = <Socket>[];

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_restore_');
    settings = await SettingsService.open(
      await DatabaseService.at(p.join(dir.path, 'r.db')).database,
    );
    env = await MediaEnv.create({'song_a': 30, 'song_b': 30});
    // A "PC" that takes the connection and never answers.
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

  test('a last song that doesn\'t load doesn\'t hold the launch', () async {
    await settings.setLastPositionMs(42000);
    final player = PlayerStateModel(settings: settings);
    final watch = Stopwatch()..start();
    await player.restoreTrack(
      filePath: 'http://127.0.0.1:${silent.port}/library/audio/x.m4a',
      title: 'From the PC',
      author: 'test',
      trackId: 'pcsongpcson',
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    expect(player.title, 'From the PC'); // shown, ready to try
    player.dispose();
  }, skip: skip);

  test('a last song that loads still goes back to where it was', () async {
    await settings.setLastPositionMs(12000);
    final player = PlayerStateModel(settings: settings);
    await player.restoreTrack(
      filePath: env.files['song_a']!.path,
      title: 'song_a',
      author: 'test',
      trackId: 'song_a',
    );
    final end = DateTime.now().add(const Duration(seconds: 10));
    while (player.player.state.position < const Duration(seconds: 11) &&
        DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(player.player.state.position.inMilliseconds, closeTo(12000, 600));
    expect(player.isPlaying, isFalse);
    player.dispose();
  }, skip: skip);

  test('a server still starting: it opens after, as play was left', () async {
    await settings.setLastPositionMs(0);
    final player = PlayerStateModel(settings: settings);
    final started = Completer<void>();
    player.waitToOpen = (_) => started.isCompleted ? null : started.future;
    await player.restoreTrack(
      filePath: env.files['song_a']!.path,
      title: 'song_a',
      author: 'test',
      trackId: 'song_a',
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(player.player.state.playlist.medias, isEmpty); // not yet
    await player.player.play(); // pressed meanwhile
    started.complete();
    final end = DateTime.now().add(const Duration(seconds: 10));
    while (player.player.state.position < const Duration(seconds: 1) &&
        DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(player.player.state.position.inMilliseconds, greaterThan(900));
    player.dispose();
  }, skip: skip);

  test('another song opened before it loads isn\'t moved', () async {
    await settings.setLastPositionMs(20000);
    final player = PlayerStateModel(settings: settings);
    await player.restoreTrack(
      filePath: 'http://127.0.0.1:${silent.port}/library/audio/y.m4a',
      title: 'From the PC',
      author: 'test',
      trackId: 'pcsongpcso2',
    );
    player.openTrack(
      filePath: env.files['song_b']!.path,
      title: 'song_b',
      author: 'test',
      trackId: 'song_b',
      play: false,
    );
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(player.player.state.position, lessThan(const Duration(seconds: 1)));
    player.dispose();
  }, skip: skip);

  test('a stuck stream goes to the PC\'s copy, at its second', () async {
    await settings.setLastPositionMs(9000);
    final player = PlayerStateModel(settings: settings);
    await player.restoreTrack(
      filePath: 'http://127.0.0.1:${silent.port}/play/pcsongpcso3?quality=high',
      title: 'From the PC',
      author: 'test',
      trackId: 'pcsongpcso3',
    );
    expect(player.onStreamNotStarted, isTrue);
    await player.switchSource('pcsongpcso3', env.files['song_a']!.path);
    expect(player.currentFile, env.files['song_a']!.path);
    expect(player.onStreamNotStarted, isFalse);
    final end = DateTime.now().add(const Duration(seconds: 10));
    while (player.player.state.position < const Duration(seconds: 8) &&
        DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(player.player.state.position.inMilliseconds, closeTo(9000, 600));
    expect(player.isPlaying, isFalse);
    player.dispose();
  }, skip: skip);

  test('a song not from the stream, or another one, is left alone', () async {
    final player = PlayerStateModel(settings: settings);
    player.openTrack(
      filePath: env.files['song_a']!.path,
      title: 'song_a',
      author: 'test',
      trackId: 'song_a',
      play: false,
    );
    expect(player.onStreamNotStarted, isFalse);
    await player.switchSource('song_a', env.files['song_b']!.path);
    expect(player.currentFile, env.files['song_a']!.path);
    await player.switchSource('song_b', env.files['song_b']!.path);
    expect(player.currentFile, env.files['song_a']!.path);
    player.dispose();
  }, skip: skip);
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/platform/app_rest.dart';
import 'package:burbeat/features/handoff/state/handoff.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/remote/state/remote_control.dart';
import 'package:burbeat/features/sync/state/library_sync.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'handoff_test.dart' show FakePlayer;

void main() {
  const after = Duration(minutes: 10);

  group('when it rests', () {
    late FakePlayer player;
    late AppRest rest;

    setUp(() {
      player = FakePlayer();
      rest = AppRest(player: player, isPlaying: () => player.isPlaying);
    });

    void play(bool on) {
      player.isPlaying = on;
      player.notifyListeners();
    }

    testWidgets('hidden and silent for a while; opened, no more', (t) async {
      rest.start();
      await t.pump(after * 2);
      expect(rest.isResting, isFalse, reason: 'on screen');

      rest.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(rest.isVisible, isFalse);
      await t.pump(after - const Duration(seconds: 1));
      expect(rest.isResting, isFalse);
      await t.pump(const Duration(seconds: 1));
      expect(rest.isResting, isTrue);

      var awake = false;
      rest.awake.then((_) => awake = true);
      await t.pump();
      expect(awake, isFalse);
      rest.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await t.pump();
      expect((awake, rest.isResting), (true, false));
      rest.dispose();
    });

    testWidgets('never while something plays; playing wakes it', (t) async {
      play(true);
      rest.start();
      rest.didChangeAppLifecycleState(AppLifecycleState.hidden);
      await t.pump(after * 3);
      expect(rest.isResting, isFalse);

      play(false);
      await t.pump(after ~/ 2);
      play(true); // a pause shorter than that doesn't count
      play(false);
      await t.pump(after ~/ 2);
      expect(rest.isResting, isFalse);
      await t.pump(after ~/ 2);
      expect(rest.isResting, isTrue);

      play(true); // from the headphones, still hidden
      expect(rest.isResting, isFalse);
      rest.dispose();
    });
  });

  test('resting, nothing is asked to the PC; awake, it goes on', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_rest_');
    final db = DatabaseService.at(p.join(dir.path, 'r.db'));
    final settings = await SettingsService.open(await db.database);
    final library = LibraryModel(settings, db: db);
    final playlists = PlaylistsModel(settings, db: db);
    final asked = <String>[];
    final client = MockClient((req) async {
      asked.add(req.url.path);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return http.Response(switch (req.url.path) {
        '/now' => '[]',
        '/remote/orders' => '{"orders": []}',
        '/pair/check' => '{"device": "pc"}',
        _ =>
          '{"rev": 0, "songs": [], "playlists": [], "entries": [], '
              '"on_pc": []}',
      }, 200);
    });
    final player = FakePlayer();
    final queue = QueueStateModel(player);
    const often = Duration(milliseconds: 15);
    final rest = AppRest(
      player: player,
      isPlaying: () => player.isPlaying,
      after: Duration.zero,
    );
    final handoff = Handoff(
      settings: settings,
      isOn: () => true,
      player: player,
      queue: queue,
      library: library,
      client: client,
      pause: player.pause,
      lookEvery: often,
    );
    final remote = RemoteControl(
      settings: settings,
      isOn: () => true,
      player: player,
      queue: queue,
      handoff: handoff,
      client: client,
      awake: () => rest.awake,
    );
    final sync = LibrarySync(
      settings: settings,
      library: library,
      playlists: playlists,
      client: client,
      recentDir: () async => dir,
      every: const Duration(milliseconds: 80),
    );
    rest
      ..start()
      ..addListener(() {
        handoff.rest(rest.isResting);
        sync.rest(rest.isResting);
      });
    Future<Set<String>> during() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      asked.clear();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return asked.toSet();
    }

    handoff.start();
    remote.start();
    await sync.start();
    const all = {'/now', '/remote/orders', '/pair/check'};
    expect(await during(), containsAll(all));

    rest.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(await during(), isEmpty);
    expect(rest.isResting, isTrue);

    rest.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(await during(), containsAll(all));

    // Quiet again, so nothing is halfway.
    rest.didChangeAppLifecycleState(AppLifecycleState.paused);
    await during();
    remote.dispose();
    handoff.dispose();
    sync.dispose();
    rest.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await (await db.database).close();
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });
}

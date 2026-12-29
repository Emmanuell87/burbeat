// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// In the bubble nothing shows the position, so nothing is told of it (it
// redrew the hidden full window 5 times a second); out of it, it shows at
// once. With the real player (media_kit / libmpv).

import 'package:burbeat/core/platform/app_window.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/media_env.dart';

void main() {
  final skip = MediaEnv.skipReason;
  late MediaEnv env;

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    env = await MediaEnv.create({'quiet': 12});
  });

  tearDownAll(() async {
    if (skip != null) return;
    await env.dispose();
  });

  test('the position is told in the window, not in the bubble', () async {
    final player = PlayerStateModel();
    final bubble = AppWindow.instance.isBubble;
    addTearDown(() {
      bubble.value = false;
      player.dispose();
    });
    player.openTrack(
      filePath: env.files['quiet']!.path,
      title: 'quiet',
      author: 'test',
      trackId: 'quiet',
    );
    await Future<void>.delayed(const Duration(seconds: 2));
    var told = 0;
    player.addListener(() => told++);

    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(told, greaterThan(4));

    bubble.value = true;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    told = 0;
    final before = player.position;
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(told, 0);
    // It keeps count all the same.
    expect(player.position, greaterThan(before));

    // The miniplayer beside it does show it.
    final window = AppWindow.instance.bubble;
    void peek(bool on) => window.value = (
      edge: window.value.edge,
      out: true,
      peek: on,
      circle: window.value.circle,
      mini: window.value.mini,
    );
    peek(true);
    expect(told, 1);
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    expect(told, greaterThan(3));
    peek(false);
    await Future<void>.delayed(const Duration(milliseconds: 300));

    // Paused there, the last position must show too.
    await player.pause();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    told = 0;
    bubble.value = false;
    expect(told, 1);
  }, skip: skip);
}

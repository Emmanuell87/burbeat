// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// The real player (media_kit / libmpv) takes the options set on every
// platform: a name this mpv doesn't know would only print an error.

import 'package:burbeat/features/player/data/audio/mpv_platform_options.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

import 'helpers/media_env.dart';

void main() {
  final skip = MediaEnv.skipReason;
  late MediaEnv env;

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    env = await MediaEnv.create({'x': 1}); // loads libmpv
  });

  tearDownAll(() async {
    if (skip != null) return;
    await env.dispose();
  });

  test('a network open gives up after 15 s', () async {
    final player = PlayerStateModel();
    await applyPlatformAudioOptions(player.player);
    final native = player.player.platform as NativePlayer;
    expect(double.parse(await native.getProperty('network-timeout')), 15);
    await player.player.dispose();
  }, skip: skip);
}

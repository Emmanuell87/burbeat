// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// The player tests used to crash now and then as they started: media_kit
// (debug only) keeps a memory address in a temp file named after the process
// id, Windows gives those out again, and the address of a process long gone
// was read. MediaEnv clears it first.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

import 'helpers/media_env.dart';

void main() {
  final skip = MediaEnv.skipReason;

  test('an address left by another process with this id isn\'t read', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    MediaEnv.addressFile.writeAsStringSync('4096'); // never readable
    final env = await MediaEnv.create({'env': 1});
    final player = Player();
    await player.open(Media(env.files['env']!.path), play: false);
    expect(MediaEnv.addressFile.readAsStringSync(), isNot('4096'));
    await player.dispose();
    await env.dispose();
  }, skip: skip);
}

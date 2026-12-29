// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// "Normalize volume" in the real player (media_kit / libmpv): each song
// opens with its gain, and that's what comes out. mpv writes its output to
// a WAV file (ao=pcm, as fast as it can) and ffmpeg measures it.
//
// An earlier version set an `af=lavfi` filter: the property took it, but
// this mpv was built without its lavfi bridge and no audio started at all.
// So these tests check the sound, not the setting.

import 'dart:async';
import 'dart:io';

import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/media_env.dart';

void main() {
  final skip = MediaEnv.skipReason;
  late MediaEnv env;
  late Directory dir;
  late String tone;

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('burbeat_gain_');
    await databaseFactory.setDatabasesPath(dir.path);
    env = await MediaEnv.create({'x': 1}); // loads libmpv
    // A tone at a quarter of full scale: room for +6 dB without clipping.
    tone = p.join(dir.path, 'tone.m4a');
    final r = await Process.run('ffmpeg', [
      '-v',
      'error',
      '-f',
      'lavfi',
      '-i',
      'aevalsrc=0.25*sin(2*PI*440*t):d=4',
      '-c:a',
      'aac',
      tone,
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
  });

  tearDownAll(() async {
    if (skip != null) return;
    await env.dispose();
  });

  /// Plays the tone with [gain] and returns how loud it came out (dB).
  Future<double> playedAt(double gain, {String id = 'tone'}) async {
    final out = p.join(dir.path, 'out_${gain}_$id.wav');
    final player = PlayerStateModel()..gainFor = (_) => gain;
    final native = player.player.platform as NativePlayer;
    await native.setProperty('ao', 'pcm');
    await native.setProperty('ao-pcm-file', out);
    String? error;
    final sub = player.player.stream.error.listen((e) => error = e);
    final done = player.player.stream.completed.firstWhere((c) => c);
    player.openTrack(filePath: tone, title: id, author: 't', trackId: id);
    await done.timeout(const Duration(seconds: 15));
    await sub.cancel();
    player.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(error, isNull, reason: 'the song must play');
    final r = await Process.run('ffmpeg', [
      '-hide_banner',
      '-nostats',
      '-i',
      out,
      '-af',
      'volumedetect',
      '-f',
      'null',
      '-',
    ]);
    final m = RegExp(r'mean_volume: (-?[\d.]+) dB').firstMatch('${r.stderr}');
    expect(m, isNotNull, reason: 'nothing came out: ${r.stderr}');
    return double.parse(m!.group(1)!);
  }

  test('the song plays, as loud as its gain says', () async {
    final base = await playedAt(0);
    expect(await playedAt(-6), closeTo(base - 6, 0.3));
    expect(await playedAt(5.5), closeTo(base + 5.5, 0.3));
  }, skip: skip);

  test('turning it off applies to the song playing', () async {
    var gain = -5.0;
    final player = PlayerStateModel()..gainFor = (_) => gain;
    final native = player.player.platform as NativePlayer;
    await native.setProperty('ao', 'null');
    player.openTrack(filePath: tone, title: 't', author: 't', trackId: 't');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(await native.getProperty('replaygain-fallback'), startsWith('-5.0'));
    gain = 0; // as gainFor answers with the setting off
    player.refreshGain();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(await native.getProperty('replaygain-fallback'), startsWith('0.0'));
    player.dispose();
  }, skip: skip);
}

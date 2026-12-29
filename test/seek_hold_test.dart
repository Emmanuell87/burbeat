// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// After a jump in the song (a lyrics line tapped, the slider), what shows is
// where the user asked for, not what the player reports on the way there.

import 'dart:io';

import 'package:burbeat/features/player/data/lyrics_service.dart';
import 'package:burbeat/features/player/state/lyrics_model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/player/state/seek_hold.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/media_env.dart';

class _Lyrics extends LyricsService {
  @override
  Future<FoundLyrics?> fetch(
    String artist,
    String title, {
    Duration? duration,
  }) async => (
    synced: [
      for (var i = 0; i < 9; i++)
        '[00:${'${i * 5}'.padLeft(2, '0')}.00]line $i',
    ].join('\n'),
    plain: null,
  );
}

Duration _ms(int ms) => Duration(milliseconds: ms);

void main() {
  group('the hold', () {
    late DateTime now;
    late SeekHold hold;

    setUp(() {
      now = DateTime(2026);
      hold = SeekHold(clock: () => now);
    });

    Duration after(int ms, int reported) {
      now = DateTime(2026).add(_ms(ms));
      return hold.shown(_ms(reported));
    }

    test('with no jump, what the player says', () {
      expect(hold.shown(_ms(1234)), _ms(1234));
    });

    test('a jump ahead: neither where it was nor a little short of it', () {
      hold.seeked(_ms(30000));
      expect(after(20, 8000), _ms(30000));
      expect(after(60, 30000), _ms(30000));
      expect(after(90, 29780), _ms(30000));
      expect(after(200, 29900), _ms(30000));
      expect(after(400, 30100), _ms(30100));
    });

    test('a jump back: not where it was, nor a line back to its start', () {
      hold.seeked(_ms(10000));
      expect(after(20, 50000), _ms(10000));
      expect(after(40, 10900), _ms(10000));
      expect(after(80, 9800), _ms(10000));
      expect(after(500, 10300), _ms(10300));
    });

    test('it lets go: the song may be elsewhere for good', () {
      hold.seeked(_ms(30000));
      expect(after(1600, 2000), _ms(2000));
      expect(after(1700, 2100), _ms(2100));
    });
  });

  group('the player and the lyrics', () {
    final skip = MediaEnv.skipReason;
    late MediaEnv env;
    late PlayerStateModel player;

    setUpAll(() async {
      if (skip != null) return;
      TestWidgetsFlutterBinding.ensureInitialized();
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final dir = await Directory.systemTemp.createTemp('burbeat_seek_');
      await databaseFactory.setDatabasesPath(dir.path);
      env = await MediaEnv.create({'song_a': 47, 'song_b': 34});
    });

    tearDownAll(() async {
      if (skip == null) await env.dispose();
    });

    setUp(() {
      if (skip == null) player = PlayerStateModel();
    });

    tearDown(() {
      if (skip == null) player.dispose();
    });

    Future<void> open(String id) async {
      player.openTrack(
        filePath: env.files[id]!.path,
        title: id,
        author: 'test',
        trackId: id,
        play: false,
      );
      await player.decodedDurationOf(id);
      await Future<void>.delayed(_ms(400));
    }

    test('a line tapped is the current one at once, and stays', () async {
      await open('song_a');
      final lyrics = LyricsModel(_Lyrics(), player);
      final end = DateTime.now().add(const Duration(seconds: 5));
      while (lyrics.lines.isEmpty && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(_ms(20));
      }
      await player.seek(_ms(12000));
      await Future<void>.delayed(_ms(1700));
      expect(lyrics.currentIndex, 2);

      final seen = <int>[];
      lyrics.addListener(() => seen.add(lyrics.currentIndex));
      await player.seek(lyrics.lines[6].time);
      // What the phone says after the jump.
      for (final ms in [12200, 30000, 29780, 29950]) {
        player.reportPosition(_ms(ms));
        await Future<void>.delayed(_ms(250));
      }
      expect(seen.toSet(), {6});
      lyrics.dispose();
    });

    test('another song opened right after doesn\'t keep the jump', () async {
      await open('song_a');
      await player.seek(_ms(30000));
      expect(player.position, _ms(30000));
      await open('song_b');
      expect(player.position, lessThan(_ms(1000)));
    });
  }, skip: MediaEnv.skipReason);
}

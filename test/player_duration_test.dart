// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Race-condition tests for track durations, run against the real player
// (media_kit / libmpv) with generated audio files of known length.
//
// Before the fix, `PlayerStateModel.duration` kept the previous track's value
// after a new track was opened, so readers (lyrics lookup) attributed it to
// the new track and stored it in the library.

import 'dart:io';
import 'dart:math';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/state/lyrics_model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/features/player/data/lyrics_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/media_env.dart';

/// Records every lookup instead of hitting LRCLib.
class _RecordingLyricsService extends LyricsService {
  final calls = <({String title, Duration? duration})>[];

  @override
  Future<FoundLyrics?> fetch(
    String artist,
    String title, {
    Duration? duration,
  }) async {
    calls.add((title: title, duration: duration));
    return null;
  }
}

void main() {
  final skip = MediaEnv.skipReason;
  late MediaEnv env;
  late PlayerStateModel player;

  Duration lengthOf(String id) => env.files[id]!.length;

  void open(String id) => player.openTrack(
    filePath: env.files[id]!.path,
    title: id,
    author: 'test',
    trackId: id,
  );

  setUpAll(() async {
    if (skip != null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dbDir = await Directory.systemTemp.createTemp('burbeat_db_');
    await databaseFactory.setDatabasesPath(dbDir.path);
    // b and e share a length on purpose (see "same length" test).
    env = await MediaEnv.create({
      'song_a': 21,
      'song_b': 34,
      'song_c': 47,
      'song_d': 58,
      'song_e': 34,
    });
  });

  tearDownAll(() async {
    if (skip != null) return;
    await env.dispose();
  });

  setUp(() {
    if (skip != null) return;
    player = PlayerStateModel();
  });

  tearDown(() {
    if (skip != null) return;
    player.dispose();
  });

  test('opening a track clears the previous track duration', () async {
    open('song_a');
    final a = await player.decodedDurationOf('song_a');
    expect(a, isNotNull);
    expect(
      sameLength(a!, lengthOf('song_a')),
      isTrue,
      reason: 'a resolved to $a',
    );

    open('song_b');
    expect(
      player.duration,
      Duration.zero,
      reason:
          'duration still holds the previous track (a) right after '
          'opening b — this is the original bug',
    );

    final b = await player.decodedDurationOf('song_b');
    expect(b, isNotNull);
    expect(
      sameLength(b!, lengthOf('song_b')),
      isTrue,
      reason: 'b resolved to $b',
    );
  }, skip: skip);

  test(
    'rapid switching never attributes a length to the wrong track',
    () async {
      final events = <({String trackId, Duration duration})>[];
      final sub = player.trackDurations.listen(events.add);

      // Only tracks with distinct lengths, so any mix-up is detectable.
      const ids = ['song_a', 'song_b', 'song_c', 'song_d'];
      const gapsMs = [0, 0, 0, 1, 5, 10, 20, 50, 100, 200, 400];
      final rnd = Random(42);
      var last = '';

      for (var i = 0; i < 120; i++) {
        var id = ids[rnd.nextInt(ids.length)];
        if (id == last) id = ids[(ids.indexOf(id) + 1) % ids.length];
        open(id);
        last = id;

        // What any reader sees right after a switch must never be the
        // previous track's length.
        final seen = player.duration;
        expect(
          seen == Duration.zero || sameLength(seen, lengthOf(id)),
          isTrue,
          reason: 'switch #$i to $id: duration read $seen',
        );

        final gap = gapsMs[rnd.nextInt(gapsMs.length)];
        if (gap > 0) await Future<void>.delayed(Duration(milliseconds: gap));
      }

      final settled = await player.decodedDurationOf(last);
      await sub.cancel();

      expect(settled, isNotNull);
      expect(sameLength(settled!, lengthOf(last)), isTrue);
      expect(events, isNotEmpty);

      final wrong = events
          .where((e) => !sameLength(e.duration, lengthOf(e.trackId)))
          .map((e) => '${e.trackId}=${e.duration}')
          .toList();
      expect(wrong, isEmpty, reason: 'mis-attributed durations: $wrong');
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'a track with the same length as the previous one still resolves',
    () async {
      open('song_b');
      await player.decodedDurationOf('song_b');

      open('song_e'); // same length as b, different file
      final e = await player.decodedDurationOf('song_e');
      expect(
        e,
        isNotNull,
        reason:
            'the player never reported a duration for e (identical '
            'value to b may be deduplicated)',
      );
      expect(sameLength(e!, lengthOf('song_e')), isTrue);
    },
    skip: skip,
  );

  test('reopening the same track resolves its length again', () async {
    open('song_c');
    await player.decodedDurationOf('song_c');

    open('song_c');
    expect(player.duration, Duration.zero);
    final c = await player.decodedDurationOf('song_c');
    expect(c, isNotNull, reason: 'no duration reported on reopen');
    expect(sameLength(c!, lengthOf('song_c')), isTrue);
  }, skip: skip);

  test('restoring a session then opening another track at once', () async {
    final restoring = player.restoreTrack(
      filePath: env.files['song_a']!.path,
      title: 'song_a',
      author: 'test',
      trackId: 'song_a',
    );
    open('song_d');
    await restoring;

    final d = await player.decodedDurationOf('song_d');
    expect(d, isNotNull);
    expect(
      sameLength(d!, lengthOf('song_d')),
      isTrue,
      reason: 'd resolved to $d',
    );
  }, skip: skip);

  test(
    'lyrics see seeks as jumps, not normal playback',
    () async {
      final lyrics = LyricsModel(_RecordingLyricsService(), player);
      addTearDown(lyrics.dispose);
      open('song_d'); // 58s
      await player.decodedDurationOf('song_d');

      // Plain playback for a while: no jump.
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final afterPlaying = lyrics.seekCount;

      await player.player.seek(const Duration(seconds: 30));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(lyrics.seekCount, greaterThan(afterPlaying), reason: 'forward');

      final afterForward = lyrics.seekCount;
      await player.player.seek(const Duration(seconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(lyrics.seekCount, greaterThan(afterForward), reason: 'backward');

      // And playing on from there is not a jump.
      final afterBackward = lyrics.seekCount;
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      expect(lyrics.seekCount, afterBackward);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'lyrics lookups and the library use each track\'s real length '
    'under rapid switching',
    () async {
      final db = DatabaseService();
      const ids = ['song_a', 'song_b', 'song_c', 'song_d'];

      // Seed the library with the corruption the bug produced: missing
      // lengths and lengths copied from the previously played track.
      const seeded = {'song_a': 0, 'song_b': 21, 'song_c': 34, 'song_d': 47};
      for (final MapEntry(key: id, value: sec) in seeded.entries) {
        await db.insertSong(
          Song(
            youtubeId: id,
            title: id,
            author: 'test',
            filePath: env.files[id]!.path,
            duration: sec,
          ),
        );
      }

      // Same wiring as main.dart.
      final sync = player.trackDurations.listen(
        (e) => db.saveDuration(e.trackId, e.duration),
      );
      final service = _RecordingLyricsService();
      final lyrics = LyricsModel(service, player);

      // Mix of instant switches (lookups get superseded) and longer stays
      // (lookups complete while the next switch happens).
      const gapsMs = [0, 0, 10, 50, 150, 300, 600, 900];
      final rnd = Random(7);
      var last = '';
      for (var i = 0; i < 40; i++) {
        var id = ids[rnd.nextInt(ids.length)];
        if (id == last) id = ids[(ids.indexOf(id) + 1) % ids.length];
        open(id);
        last = id;
        await Future<void>.delayed(
          Duration(milliseconds: gapsMs[rnd.nextInt(gapsMs.length)]),
        );
      }
      // Let every track be looked up at least once.
      for (final id in ids) {
        open(id);
        await Future<void>.delayed(const Duration(milliseconds: 900));
      }

      await sync.cancel();
      lyrics.dispose();

      expect(service.calls, isNotEmpty);
      final wrongLookups = service.calls
          .where(
            (c) =>
                c.duration == null ||
                (c.duration!.inSeconds - lengthOf(c.title).inSeconds).abs() > 1,
          )
          .map((c) => '${c.title}=${c.duration}')
          .toList();
      expect(
        wrongLookups,
        isEmpty,
        reason: 'lyrics searched with the wrong length: $wrongLookups',
      );
      for (final id in ids) {
        expect(
          service.calls.any((c) => c.title == id),
          isTrue,
          reason: 'no lookup for $id',
        );
      }

      for (final id in ids) {
        final song = await db.getByYoutubeId(id);
        expect(
          (song!.duration - lengthOf(id).inSeconds).abs() <= 1,
          isTrue,
          reason:
              'library length for $id is ${song.duration}s, '
              'expected ${lengthOf(id).inSeconds}s',
        );
      }
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

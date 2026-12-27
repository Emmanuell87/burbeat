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

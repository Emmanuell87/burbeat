// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/queue/data/queue_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final songs = [
    for (var i = 0; i < 8; i++)
      Song(
        youtubeId: 'song_0$i',
        title: 'Song $i',
        author: 'Artist',
        filePath: 'C:/none/song_0$i.m4a',
      ),
  ];

  group('QueueService.setBaseQueueShuffled', () {
    test('turns shuffle on and starts the shuffled order at the current '
        'song', () {
      final q = QueueService();
      final cur = q.setBaseQueueShuffled(songs);

      expect(q.shuffleEnabled, isTrue);
      expect(cur, isNotNull);
      expect(q.current, cur);
      expect(q.baseIndex, 0);
      expect(q.baseActive.first, cur);
      // Every song once; the playlist's own order is kept for later.
      expect(q.baseActive.toSet(), songs.toSet());
      expect(q.baseActive, hasLength(songs.length));
      expect(q.baseOriginal, songs);
    });

    test('turning shuffle off returns to the list order from the current '
        'song', () {
      final q = QueueService()..setBaseQueueShuffled(songs);
      final cur = q.current;
      q.setShuffle(false);

      expect(q.shuffleEnabled, isFalse);
      expect(q.baseActive, songs);
      expect(q.current, cur);
      expect(q.baseActive[q.baseIndex], cur);
    });

    test('an empty list loads nothing', () {
      final q = QueueService();
      expect(q.setBaseQueueShuffled(const []), isNull);
      expect(q.current, isNull);
    });
  });

  test('removeFromBase: the current one and Up Next stay, and it goes on '
      'where it was', () {
    for (final shuffle in [false, true]) {
      final q = QueueService()
        ..setBaseQueue(songs, startAt: 3)
        ..setRepeat(RepeatMode.all);
      if (shuffle) q.setShuffle(true);
      q
        ..enqueueUpNext(songs[5])
        ..removeFromBase(
          (s) => const {
            'song_01',
            'song_03',
            'song_05',
            'song_06',
            'song_07',
          }.contains(s.youtubeId),
        );
      expect(q.current, songs[3]);
      expect(q.baseActive[q.baseIndex], songs[3]);
      expect(q.upNext.single.youtubeId, 'song_05');
      final left = {songs[0], songs[2], songs[3], songs[4]};
      expect(q.baseActive.toSet(), left);
      expect(q.baseOriginal.toSet(), left);
      expect(q.next()!.youtubeId, 'song_05');
      // Then the whole list, over and over.
      expect({for (var i = 0; i < 4; i++) q.next()}, left);
    }
  });

  group('QueueService.removeWhere (a song deleted from the library)', () {
    bool Function(Song) isSong(int i) =>
        (Song s) => s.youtubeId == 'song_0$i';

    test('a song that is not playing leaves the queue; the current stays', () {
      final q = QueueService()..setBaseQueue(songs, startAt: 3);
      q.enqueueUpNext(songs[6]);
      final r = q.removeWhere(isSong(1));

      expect(r.currentRemoved, isFalse);
      expect(q.current, songs[3]);
      expect(q.baseActive, isNot(contains(songs[1])));
      expect(q.baseActive[q.baseIndex], songs[3], reason: 'index follows');
      expect(q.next(), songs[6], reason: 'Up Next untouched');
      expect(q.next(), songs[4]);
    });

    test('the playing song: on to the next one', () {
      final q = QueueService()..setBaseQueue(songs, startAt: 3);
      final r = q.removeWhere(isSong(3));

      expect(r.currentRemoved, isTrue);
      expect(r.steppedBack, isFalse);
      expect(r.current, songs[4]);
      expect(q.current, songs[4]);
      expect(q.baseActive, hasLength(songs.length - 1));
      expect(q.next(), songs[5]);
    });

    test('the playing song, with Up Next: Up Next goes first', () {
      final q = QueueService()..setBaseQueue(songs, startAt: 3);
      q.enqueueUpNext(songs[7]);
      final r = q.removeWhere(isSong(3));

      expect(r.current?.youtubeId, 'song_07');
      expect(q.next(), songs[4], reason: 'then the base, after the removed');
    });

    test('the last song: back to the one before it', () {
      final q = QueueService()..setBaseQueue(songs, startAt: 7);
      final r = q.removeWhere(isSong(7));

      expect(r.currentRemoved, isTrue);
      expect(r.steppedBack, isTrue);
      expect(r.current, songs[6]);
    });

    test('the last song with repeat all: wraps to the first', () {
      final q = QueueService()
        ..setBaseQueue(songs, startAt: 7)
        ..setRepeat(RepeatMode.all);
      final r = q.removeWhere(isSong(7));

      expect(r.steppedBack, isFalse);
      expect(r.current, songs[0]);
    });

    test('the only song: nothing left', () {
      final q = QueueService()..setBaseQueue([songs[2]]);
      final r = q.removeWhere(isSong(2));

      expect(r.currentRemoved, isTrue);
      expect(r.current, isNull);
      expect(q.current, isNull);
    });

    test('previous skips the removed song', () {
      final q = QueueService()..setBaseQueue(songs);
      q.next(); // 1
      q.next(); // 2
      q.next(); // 3
      q.removeWhere(isSong(2));

      expect(q.current, songs[3]);
      expect(q.previous(), songs[1]);
    });
  });
}

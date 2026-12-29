// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/queue/data/queue_persist.dart';
import 'package:burbeat/features/queue/data/queue_service.dart';
import 'package:flutter_test/flutter_test.dart';

QueueSnapshot _decode(QueueSnapshot snap) => QueueSnapshot.fromJson(
  jsonDecode(jsonEncode(snap.toJson())) as Map<String, dynamic>,
);

void main() {
  const empty = QueueSnapshot(
    baseOriginal: [],
    baseActive: [],
    baseIndex: -1,
    upNext: [],
    currentSong: null,
    currentFromUpNext: false,
    shuffle: true,
    repeatIndex: 1,
  );

  test('where the queue came from survives saving and loading', () {
    final back = _decode(empty.withSource(kind: 'Playlist', name: 'Gym'));
    expect(back.fromKind, 'Playlist');
    expect(back.fromName, 'Gym');
    expect(back.shuffle, isTrue);
    expect(back.repeatIndex, 1);
  });

  test('no source: nothing saved, nothing restored', () {
    expect(empty.toJson().containsKey('fromKind'), isFalse);
    final back = _decode(empty.withSource());
    expect(back.fromKind, isNull);
    expect(back.fromName, isNull);
  });

  test('a snapshot saved before sources were kept still loads', () {
    final back = QueueSnapshot.fromJson({'baseIndex': 2, 'shuffle': false});
    expect(back.baseIndex, 2);
    expect(back.fromKind, isNull);
  });

  group('songs are saved by id', () {
    Song song(String id, {String? file}) => Song(
      id: 1,
      youtubeId: id,
      title: 'Title $id',
      author: 'x',
      filePath: file ?? 'C:/old/$id.opus',
      thumbnailUrl: 'C:/old/$id.jpg',
    );

    QueueService queue(List<Song> songs, {int at = 0}) =>
        QueueService()..setBaseQueue(songs, startAt: at);

    test('no paths in it, and the library says where they are now', () {
      final saved = _decode(
        queue([song('aaaaaaaaaaa'), song('bbbbbbbbbbb')], at: 1).snapshot(),
      );
      expect(jsonEncode(saved.toJson()), isNot(contains('C:/old')));

      final q = QueueService()
        ..restoreSnapshot(
          saved,
          find: (id) => song(id, file: 'D:/new/$id.normal.opus'),
        );
      expect(q.current!.filePath, 'D:/new/bbbbbbbbbbb.normal.opus');
      expect(q.baseIndex, 1);
      expect(q.baseActive.indexOf(q.current!), 1);
    });

    test('one no longer in the library is streamed; a lost file goes', () {
      final saved = _decode(
        queue([
          song('lcl0000001'),
          song('aaaaaaaaaaa'),
          song('bbbbbbbbbbb'),
        ], at: 2).snapshot(),
      );
      final q = QueueService()
        ..restoreSnapshot(
          saved,
          find: (id) => id == 'bbbbbbbbbbb' ? song(id) : null,
        );
      expect(q.baseActive.map((s) => s.youtubeId), [
        'aaaaaaaaaaa',
        'bbbbbbbbbbb',
      ]);
      expect(q.baseActive.first.isStream, isTrue);
      expect(q.baseActive.first.title, 'Title aaaaaaaaaaa');
      expect(q.baseIndex, 1);
      expect(q.current!.youtubeId, 'bbbbbbbbbbb');
    });

    test('a queue saved with paths still opens, with the new ones', () {
      final old = song('aaaaaaaaaaa').toMap();
      final saved = QueueSnapshot.fromJson({
        'baseOriginal': [old],
        'baseActive': [old],
        'baseIndex': 0,
        'currentSong': old,
      });
      final q = QueueService()
        ..restoreSnapshot(saved, find: (id) => song(id, file: 'D:/new/a.opus'));
      expect(q.current!.filePath, 'D:/new/a.opus');
      q.restoreSnapshot(saved);
      expect(q.current!.filePath, 'C:/old/aaaaaaaaaaa.opus');
    });
  });
}

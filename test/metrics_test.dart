// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/metrics/data/play_log.dart';
import 'package:burbeat/features/metrics/state/listening_model.dart';
import 'package:burbeat/features/metrics/state/play_tracker.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/remote/state/remote_target.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A player that only says what plays.
class _Player extends ChangeNotifier implements PlayerStateModel {
  @override
  String? id;
  @override
  String? title;
  @override
  String? author;
  @override
  String? backgroundUrl;
  @override
  bool isPlaying = false;
  @override
  Duration duration = const Duration(minutes: 3);
  @override
  RemoteTarget? remote;

  void open(String song, {bool play = true}) {
    id = song;
    title = 'Song $song';
    author = 'Test Band';
    isPlaying = play;
    notifyListeners();
  }

  void setPlaying(bool on) {
    isPlaying = on;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Queue implements QueueStateModel {
  @override
  QueueSource? playingFrom = (kind: 'Playlist', name: 'Gym');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Remote implements RemoteTarget {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late Directory dir;
  var n = 0;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('burbeat_metrics_');
  });

  late DateTime now;
  late _Player player;
  late PlayLog log;
  late PlayTracker tracker;
  late StreamController<bool> completed;
  late DatabaseService db;
  var counted = 0;

  setUp(() {
    now = DateTime(2026, 12, 23, 10);
    player = _Player();
    db = DatabaseService.at(p.join(dir.path, 'm${n++}.db'));
    log = PlayLog(db: db);
    completed = StreamController<bool>();
    counted = 0;
    tracker = PlayTracker(
      player: player,
      queue: _Queue(),
      log: log,
      completed: completed.stream,
      clock: () => now,
      saveEvery: const Duration(hours: 1), // the tests move the clock
      onCounted: () => counted++,
    );
  });

  tearDown(() {
    tracker.dispose();
    completed.close();
  });

  void wait(int seconds) => now = now.add(Duration(seconds: seconds));

  test('half the song counts; a skip doesn\'t', () async {
    player.open('aaaaaaaaaa1');
    wait(10);
    player.open('bbbbbbbbbb2'); // skipped after 10 s
    wait(95);
    player.open('cccccccccc3');
    wait(5);
    await tracker.settled;

    final recent = await log.recent();
    expect([for (final s in recent) s.youtubeId], ['bbbbbbbbbb2']);
    expect(recent.single.title, 'Song bbbbbbbbbb2');
    expect(counted, 1);
    final totals = await log.totals();
    expect(totals.plays, 1);
    expect(totals.listened, const Duration(seconds: 95));
  });

  test('when a play counts: half, at most 4 min; never 30 s or less', () {
    Duration? after(int s) => PlayTracker.countsAfter(
      Duration(seconds: s),
      unknown: const Duration(seconds: 30),
    );
    expect(after(180), const Duration(seconds: 90));
    expect(after(600), const Duration(minutes: 4));
    expect(after(31), const Duration(milliseconds: 15500));
    expect(after(30), isNull);
    expect(after(0), const Duration(seconds: 30));
  });

  test('a skip before half doesn\'t count, even past 30 s', () async {
    player.open('aaaaaaaaaa1'); // 3 min long
    wait(80);
    player.open('bbbbbbbbbb2', play: false);
    await tracker.settled;
    expect(await log.recent(), isEmpty);
  });

  test('paused time and seeks don\'t count, only time playing', () async {
    player.open('aaaaaaaaaa1');
    wait(60);
    player.setPlaying(false);
    wait(600); // paused ten minutes
    player.setPlaying(true);
    wait(35);
    player.setPlaying(false);
    await tracker.settled;
    expect((await log.totals()).listened, const Duration(seconds: 95));

    // It goes on: the same row grows.
    player.setPlaying(true);
    wait(25);
    player.open('bbbbbbbbbb2', play: false);
    await tracker.settled;
    final totals = await log.totals();
    expect(totals.plays, 1);
    expect(totals.listened, const Duration(seconds: 120));
  });

  test('a song that starts again (repeat one) is another play', () async {
    player.open('aaaaaaaaaa1');
    wait(180);
    completed.add(true);
    await Future<void>.delayed(Duration.zero);
    wait(180);
    player.open('bbbbbbbbbb2', play: false);
    await tracker.settled;
    final top = await log.top(since: DateTime(2026));
    expect(top.single.plays, 2);
    expect(top.single.listened, const Duration(minutes: 6));
  });

  test('controlling another device writes nothing here', () async {
    player.remote = _Remote();
    player.open('aaaaaaaaaa1');
    wait(120);
    player.open('bbbbbbbbbb2');
    await tracker.settled;
    expect(await log.recent(), isEmpty);
  });

  test('most played lately, then played last', () async {
    Future<void> play(String id, int times) async {
      for (var i = 0; i < times; i++) {
        player.open(id);
        wait(100);
        player.open('zzzzzzzzzzz', play: false);
        wait(1);
      }
    }

    await play('aaaaaaaaaa1', 1);
    await play('bbbbbbbbbb2', 3);
    await play('cccccccccc3', 2);
    await tracker.settled;
    final top = await log.top(since: DateTime(2026));
    expect(
      [for (final s in top) s.youtubeId],
      ['bbbbbbbbbb2', 'cccccccccc3', 'aaaaaaaaaa1'],
    );
    expect(top.first.plays, 3);
    final recent = await log.recent();
    expect(
      [for (final s in recent) s.youtubeId],
      ['cccccccccc3', 'bbbbbbbbbb2', 'aaaaaaaaaa1'],
    );
    // Older than the span asked for: out of the top.
    expect(await log.top(since: now.add(const Duration(days: 1))), isEmpty);
  });

  test('the lists play the library\'s copy, else the stream', () async {
    final settings = await SettingsService.open(await db.database);
    final library = LibraryModel(settings, db: db);
    await db.insertSong(
      Song(
        youtubeId: 'aaaaaaaaaa1',
        title: 'Kept',
        author: 'Test Band',
        filePath: p.join(dir.path, 'a.opus'),
      ),
    );
    await library.load();
    final listening = ListeningModel(log: log, library: library);
    player.open('aaaaaaaaaa1');
    wait(100);
    player.open('bbbbbbbbbb2');
    wait(100);
    player.open('cccccccccc3', play: false);
    await tracker.settled;
    await listening.load();
    final songs = listening.songsFor(listening.recent);
    expect(songs.first.isStream, isTrue);
    expect(songs.first.youtubeId, 'bbbbbbbbbb2');
    expect(songs.last.title, 'Kept');
    expect(songs.last.isStream, isFalse);

    await listening.clear();
    expect(listening.recent, isEmpty);
  });
}

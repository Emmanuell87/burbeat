// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Where the lyrics come from, in order: YouTube Music timed, LRCLIB timed,
// then plain (LRCLIB's, else YouTube Music's). What's found is kept.

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/state/lyrics_model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/player/data/lyrics_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _id = 'abcdefghijk';
const _lrc = '[00:01.00]timed one\n[00:05.00]timed two';

class _Lrclib extends LyricsService {
  _Lrclib(this.answer);
  FoundLyrics? answer;
  var asked = 0;

  @override
  Future<FoundLyrics?> fetch(
    String artist,
    String title, {
    Duration? duration,
  }) async {
    asked++;
    return answer;
  }
}

class _Player extends ChangeNotifier implements PlayerStateModel {
  _Player(this.id);
  @override
  String? id;
  @override
  String? get author => 'Re:name';
  @override
  String? get title => 'FIREFLY';
  @override
  Duration position = Duration.zero;
  @override
  Future<Duration?> decodedDurationOf(
    String trackId, {
    Duration timeout = const Duration(seconds: 5),
  }) async => const Duration(seconds: 252);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final db = DatabaseService();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_lyrics_src_');
    await databaseFactory.setDatabasesPath(dir.path);
  });

  setUp(() async {
    final d = await db.database;
    await d.delete('songs');
    await db.insertSong(
      Song(
        youtubeId: _id,
        title: 'FIREFLY',
        author: 'Re:name',
        filePath: 'C:/none/a.opus',
        duration: 252,
      ),
    );
  });

  /// Loads the song's lyrics and waits until the lookup is done.
  Future<LyricsModel> load(
    _Lrclib lrclib, {
    FoundLyrics? ytm,
    List<String>? askedYtm,
    String id = _id,
  }) async {
    final model = LyricsModel(
      lrclib,
      _Player(id),
      second: (v) async {
        askedYtm?.add(v);
        return ytm;
      },
    );
    for (var i = 0; i < 50 && model.status == LyricsStatus.loading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return model;
  }

  const none = (synced: null, plain: null);

  test('YouTube Music timed first, and not looked up again', () async {
    final lrclib = _Lrclib((synced: '[00:02.00]other', plain: 'plain'));
    var m = await load(lrclib, ytm: (synced: _lrc, plain: null));
    expect(m.synced, isTrue);
    expect(m.lines.map((l) => l.text), ['timed one', 'timed two']);
    final asked = <String>[];
    lrclib.asked = 0;
    m = await load(lrclib, askedYtm: asked);
    expect(m.lines.map((l) => l.text), ['timed one', 'timed two']);
    expect(asked, isEmpty);
    expect(lrclib.asked, 0);
  });

  test('YouTube Music without times: LRCLIB\'s, and that\'s settled', () async {
    var m = await load(_Lrclib((synced: _lrc, plain: null)), ytm: none);
    expect(m.lines.first.text, 'timed one');
    final asked = <String>[];
    m = await load(_Lrclib(null), askedYtm: asked);
    expect(m.lines.first.text, 'timed one');
    expect(asked, isEmpty);
  });

  test('YouTube Music\'s go on after the song is over: LRCLIB\'s', () async {
    final m = await load(
      _Lrclib((synced: _lrc, plain: null)),
      ytm: (synced: '[00:01.00]long\n[05:00.00]version', plain: null),
    );
    expect(m.lines.first.text, 'timed one');
  });

  test('YouTube Music couldn\'t be asked: LRCLIB\'s, until it can', () async {
    var m = await load(_Lrclib((synced: _lrc, plain: null)));
    expect(m.lines.first.text, 'timed one');
    await db.saveLyricsTranslation(_id, '{}');

    // The same lines at better times: the translation stays.
    const better = '[00:01.50]timed one\n[00:05.50]timed two';
    m = await load(_Lrclib(null), ytm: (synced: better, plain: null));
    expect(m.lines.first.time, const Duration(milliseconds: 1500));
    expect(await db.getLyricsTranslation(_id), '{}');
    final asked = <String>[];
    m = await load(_Lrclib(null), askedYtm: asked);
    expect(m.lines.first.time, const Duration(milliseconds: 1500));
    expect(asked, isEmpty);
  });

  test('kept from before, other lines in YouTube Music: theirs', () async {
    await db.saveSyncedLyrics(_id, _lrc);
    await db.saveLyricsTranslation(_id, '{}');
    final m = await load(
      _Lrclib(null),
      ytm: (synced: '[00:03.00]another', plain: null),
    );
    expect(m.lines.single.text, 'another');
    expect(await db.getLyricsTranslation(_id), isNull);
  });

  test('lines out of order in the file are sung in order', () async {
    // «Sex & Drugs» in LRCLIB: an empty line written before its time. The
    // line before it stayed lit until then (2026-12-27).
    const lrc = '[01:06.14]before\n[01:12.51]\n[01:09.35]late\n[01:12.59]after';
    final lines = LyricsService().parseLrc(lrc);
    expect(lines.map((l) => l.text), ['before', 'late', '', 'after']);
    final player = _Player(_id)..position = const Duration(seconds: 71);
    await db.saveSyncedLyrics(_id, lrc);
    final m = LyricsModel(_Lrclib(null), player);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(m.lines[m.currentIndex].text, 'late');
  });

  test('LRCLIB only plain: YouTube Music\'s timed ones win', () async {
    final m = await load(
      _Lrclib((synced: null, plain: 'lrclib plain')),
      ytm: (synced: _lrc, plain: 'ytm plain'),
    );
    expect(m.synced, isTrue);
    expect(m.lines.first.text, 'timed one');
  });

  test('nothing timed: LRCLIB\'s plain, kept', () async {
    final m = await load(
      _Lrclib((synced: null, plain: 'line a\n\nline b')),
      ytm: (synced: null, plain: 'ytm plain'),
    );
    expect(m.synced, isFalse);
    expect(m.status, LyricsStatus.found);
    expect(m.lines.map((l) => l.text), ['line a', '', 'line b']);
    expect(m.currentIndex, -1);
    expect(await db.getSyncedLyrics(_id), 'line a\n\nline b');
  });

  test('LRCLIB without the song: YouTube Music\'s plain', () async {
    final m = await load(_Lrclib(null), ytm: (synced: null, plain: 'ytm'));
    expect(m.synced, isFalse);
    expect(m.lines.single.text, 'ytm');
  });

  test('none anywhere: not found', () async {
    final m = await load(_Lrclib(null));
    expect(m.status, LyricsStatus.notFound);
  });

  test('plain kept: shown, and replaced once a timed one turns up', () async {
    await db.saveSyncedLyrics(_id, 'old plain');
    final m = await load(_Lrclib((synced: _lrc, plain: 'x')));
    expect(m.synced, isTrue);
    expect(m.lines.first.text, 'timed one');
    expect(await db.getSyncedLyrics(_id), contains(_lrc));
  });

  test('timed kept: not looked up again', () async {
    await db.saveSyncedLyrics(_id, _lrc);
    final lrclib = _Lrclib((synced: '[00:09.00]newer', plain: null));
    final m = await load(lrclib);
    expect(m.lines.first.text, 'timed one');
    expect(lrclib.asked, 0);
  });

  test(
    'an imported file (not a YouTube id) isn\'t asked to YouTube Music',
    () async {
      await db.insertSong(
        Song(
          youtubeId: 'local_file_1',
          title: 'Mine',
          author: 'Me',
          filePath: 'C:/none/m.mp3',
        ),
      );
      final asked = <String>[];
      await load(_Lrclib(null), askedYtm: asked, id: 'local_file_1');
      expect(asked, isEmpty);
    },
  );
}

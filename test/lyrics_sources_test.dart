// Where the lyrics come from, in order: LRCLIB timed, YouTube Music timed,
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
  Duration get position => Duration.zero;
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

  test('LRCLIB timed first', () async {
    final m = await load(
      _Lrclib((synced: _lrc, plain: 'plain')),
      ytm: (synced: '[00:02.00]other', plain: null),
    );
    expect(m.synced, isTrue);
    expect(m.lines.map((l) => l.text), ['timed one', 'timed two']);
    expect(await db.getSyncedLyrics(_id), _lrc);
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
    expect(await db.getSyncedLyrics(_id), _lrc);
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

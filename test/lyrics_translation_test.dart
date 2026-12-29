// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// The lyrics' translation: asked for once per song, kept with the lyrics,
// and never shown over other lines.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/player/data/lyrics_service.dart';
import 'package:burbeat/features/player/state/lyrics_model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/player/widgets/lyrics_translate_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _id = 'abcdefghijk';
const _other = 'bcdefghijkl';
const _lrc = '[00:01.00]one\n[00:05.00]two';

class _Lrclib extends LyricsService {
  @override
  Future<FoundLyrics?> fetch(
    String artist,
    String title, {
    Duration? duration,
  }) async => (synced: _lrc, plain: null);
}

class _Player extends ChangeNotifier implements PlayerStateModel {
  @override
  String? id = _id;
  @override
  String? get author => 'Band';
  @override
  String? get title => 'Song';
  @override
  Duration get position => Duration.zero;
  @override
  Future<Duration?> decodedDurationOf(
    String trackId, {
    Duration timeout = const Duration(seconds: 5),
  }) async => null;

  void switchTo(String next) {
    id = next;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final db = DatabaseService();
  late SettingsService settings;
  late _Player player;
  late List<List<String>> asked;

  /// What the server answers; null: it can't.
  late Future<LyricsTranslation?> Function(List<String> lines) answer;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_lyrics_tr_');
    await databaseFactory.setDatabasesPath(dir.path);
  });

  setUp(() async {
    await (await db.database).delete('songs');
    for (final id in [_id, _other]) {
      await db.insertSong(
        Song(
          youtubeId: id,
          title: 'Song',
          author: 'Band',
          filePath: 'C:/none/$id.opus',
        ),
      );
    }
    settings = SettingsService.inMemory();
    player = _Player();
    asked = [];
    answer = (lines) async =>
        LyricsTranslation([for (final l in lines) 'es $l']);
  });

  Future<void> until(bool Function() ready) async {
    for (var i = 0; i < 200 && !ready(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(ready(), isTrue);
  }

  Future<LyricsModel> load() async {
    final model = LyricsModel(
      _Lrclib(),
      player,
      settings: settings,
      translator: (lines, to) {
        expect(to, 'es');
        asked.add(lines);
        return answer(lines);
      },
    );
    await until(() => model.status == LyricsStatus.found);
    return model;
  }

  test('not asked for until turned on; then it stays on', () async {
    final m = await load();
    expect(asked, isEmpty);
    expect(m.translation, isNull);

    expect(await m.setTranslating(true), TranslationStatus.shown);
    expect(m.translation, ['es one', 'es two']);
    expect(settings.translateLyrics, isTrue);

    player.switchTo(_other);
    expect(m.translation, isNull);
    await until(() => m.translation != null);
    expect(asked, hasLength(2));

    expect(await m.setTranslating(false), TranslationStatus.none);
    expect(m.translation, isNull);
    expect(settings.translateLyrics, isFalse);
  });

  test('kept with the lyrics: not asked again', () async {
    await (await load()).setTranslating(true);
    await until(() => asked.length == 1);
    final again = await load();
    await until(() => again.translation != null);
    expect(again.translation, ['es one', 'es two']);
    expect(asked, hasLength(1));

    // Other lyrics: that translation was of the ones before.
    await db.saveSyncedLyrics(_id, '[00:01.00]another');
    expect(await db.getLyricsTranslation(_id), isNull);
  });

  test('already in Spanish: nothing to show, and it is remembered', () async {
    answer = (_) async => const LyricsTranslation(null);
    final m = await load();
    expect(await m.setTranslating(true), TranslationStatus.sameLanguage);
    expect(m.translation, isNull);
    final again = await load();
    await until(
      () => again.translationStatus == TranslationStatus.sameLanguage,
    );
    expect(asked, hasLength(1));
  });

  test('without the server, or lines that do not match: none, and asked '
      'again next time', () async {
    answer = (_) async => null;
    final m = await load();
    expect(await m.setTranslating(true), TranslationStatus.failed);
    answer = (_) async => const LyricsTranslation(['only one']);
    expect(await m.setTranslating(true), TranslationStatus.failed);
    expect(await db.getLyricsTranslation(_id), isNull);
    answer = (_) async => const LyricsTranslation(['uno', 'dos']);
    expect(await m.setTranslating(true), TranslationStatus.shown);
    expect(m.translation, ['uno', 'dos']);
  });

  test('one that arrives after the song changed is dropped', () async {
    final slow = Completer<LyricsTranslation?>();
    answer = (_) => slow.future;
    final m = await load();
    final first = m.setTranslating(true);
    await until(() => asked.length == 1);
    answer = (_) async => const LyricsTranslation(['uno', 'dos']);
    player.switchTo(_other);
    await until(() => m.translation != null);
    slow.complete(const LyricsTranslation(['wrong', 'wrong']));
    await first;
    expect(m.translation, ['uno', 'dos']);
  });

  test('what the server is asked, and its answers', () async {
    Future<LyricsTranslation?> ask(http.Response response) => DownloadService(
      httpClient: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/translate');
        expect(jsonDecode(request.body), {
          'lines': ['a', ''],
          'to': 'es',
        });
        return response;
      }),
    ).translateLyrics(['a', ''], 'es');

    http.Response json(Object body, [int code = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), code);
    expect(
      (await ask(
        json({
          'from': 'en',
          'lines': ['canción', ''],
        }),
      ))!.lines,
      ['canción', ''],
    );
    expect((await ask(json({'from': 'es', 'lines': null})))!.lines, isNull);
    expect(await ask(json({'detail': 'x'}, 502)), isNull);
    // A server from before this has no such address.
    expect(await ask(json({'detail': 'Not Found'}, 404)), isNull);
  });

  testWidgets('the button turns it on and off, and says when it could not', (
    tester,
  ) async {
    late LyricsModel m;
    answer = (_) async => null;
    await tester.runAsync(() async => m = await load());
    await tester.pumpWidget(
      ChangeNotifierProvider<LyricsModel>.value(
        value: m,
        child: const MaterialApp(
          home: Scaffold(
            body: LyricsTranslateButton(
              color: Colors.white,
              activeColor: Colors.orange,
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Translate (automatic)'));
      await until(() => m.translationStatus == TranslationStatus.failed);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
    expect(find.text('Couldn\'t translate the lyrics'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide translation'));
    await tester.pump();
    expect(m.translating, isFalse);
  });
}

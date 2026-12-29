// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/state/loudness_book.dart';
import 'package:burbeat/features/settings/state/playback_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The PC: knows some songs, is still measuring others. Songs are sent
/// with where their sound starts and stops, unless [old] (measured before
/// the silence was).
class FakePc {
  final known = <String, Map<String, double?>>{};
  final old = <String>{};
  final measuring = <String>{};
  final asked = <Map<String, dynamic>>[];

  http.Client get client => MockClient((req) async {
    final body = jsonDecode(req.body) as Map<String, dynamic>;
    asked.add(body);
    final ids = (body['ids'] as List).cast<String>();
    return http.Response(
      jsonEncode({
        'songs': {
          for (final id in ids)
            if (known[id] case final m?)
              id: old.contains(id) ? m : {'start': 0.0, 'end': null, ...m},
        },
        'pending': [
          for (final id in ids)
            if (measuring.contains(id)) id,
        ],
      }),
      200,
    );
  });
}

void main() {
  late Directory dir;
  late SettingsService settings;
  var n = 0;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('burbeat_loudness_');
    settings = await SettingsService.open(
      await DatabaseService.at(p.join(dir.path, 's.db')).database,
    );
  });

  Song song(String id, {String? file}) => file == null
      ? Song.stream(youtubeId: id, title: id, author: 'a')
      : Song(youtubeId: id, title: id, author: 'a', filePath: file);

  group('gain', () {
    test('a loud song goes down to -14 LUFS', () {
      expect(LoudnessBook.gainOf((i: -9.0, peak: 1.6)), -5.0);
    });
    test('a quiet one goes up only as far as its peak allows', () {
      // A quiet upload: 14 dB short, room for 11.7.
      expect(LoudnessBook.gainOf((i: -28.1, peak: -12.7)), closeTo(11.7, 1e-9));
    });
    test('a quiet one with room goes all the way', () {
      expect(LoudnessBook.gainOf((i: -20.0, peak: -10.0)), 6.0);
    });
    test('Quiet and Loud: other levels, the same ceiling', () {
      const m = (i: -20.0, peak: -10.0);
      expect(LoudnessBook.gainOf(m, level: Loudness.quiet.lufs), 1.0);
      // Loud wants +9, the peak leaves room for 9.
      expect(LoudnessBook.gainOf(m, level: Loudness.loud.lufs), 9.0);
      // Loud wants -2, but the peak (+1.6) needs -2.6 to stay under -1.
      expect(
        LoudnessBook.gainOf((i: -9.0, peak: 1.6), level: -11),
        closeTo(-2.6, 1e-9),
      );
    });
  });

  ({LoudnessBook book, DatabaseService db}) make(
    FakePc pc, {
    bool isPc = false,
    DatabaseService? db,
  }) {
    db ??= DatabaseService.at(p.join(dir.path, 'l${n++}.db'));
    final book = LoudnessBook(
      settings: settings,
      isOn: () => true,
      isPc: () => isPc,
      db: db,
      client: pc.client,
      settle: Duration.zero,
      retry: const Duration(hours: 1),
    );
    return (book: book, db: db);
  }

  test('asks for the songs it doesn\'t know, keeps the answers', () async {
    final pc = FakePc()
      ..known['aaaaaaaaaa1'] = {'i': -9.0, 'peak': 0.0}
      ..measuring.add('bbbbbbbbbb2');
    final (:book, :db) = make(pc);
    await book.load();
    book.want([
      song('aaaaaaaaaa1'),
      song('bbbbbbbbbb2'),
      song('lclXXXXXXXX', file: 'C:/x.m4a'), // a local import, on a phone
    ]);
    await book.ask();
    expect(pc.asked.single['ids'], ['aaaaaaaaaa1', 'bbbbbbbbbb2']);
    expect(pc.asked.single.containsKey('files'), isFalse);
    expect(book.gainFor('aaaaaaaaaa1'), -5.0);
    expect(book.gainFor('bbbbbbbbbb2'), 0); // still measuring

    // Again: only the one still pending.
    pc.known['bbbbbbbbbb2'] = {'i': -20.0, 'peak': -10.0};
    pc.measuring.clear();
    await book.ask();
    expect(pc.asked.last['ids'], ['bbbbbbbbbb2']);
    expect(book.gainFor('bbbbbbbbbb2'), 6.0);

    // Kept: a new launch knows them without asking.
    final again = make(FakePc(), db: db).book;
    await again.load();
    expect(again.of('aaaaaaaaaa1'), (i: -9.0, peak: 0.0));
    again.want([song('aaaaaaaaaa1'), song('bbbbbbbbbb2')]);
    await again.ask();
  });

  test('the PC\'s app names its files, local imports too', () async {
    final pc = FakePc();
    final f = File(p.join(dir.path, 'song.m4a'))..writeAsStringSync('x');
    final mine = File(p.join(dir.path, 'mine.mp3'))..writeAsStringSync('x');
    final book = make(pc, isPc: true).book;
    book.want([
      song('aaaaaaaaaa1', file: f.path),
      song('lclXXXXXXXX', file: mine.path),
      song('cccccccccc3'), // only on the phone: the PC fetches it
    ]);
    await book.ask();
    expect(pc.asked.single['ids'], [
      'aaaaaaaaaa1',
      'lclXXXXXXXX',
      'cccccccccc3',
    ]);
    expect(pc.asked.single['files'], {
      'aaaaaaaaaa1': f.path,
      'lclXXXXXXXX': mine.path,
    });
  });

  test('what the PC couldn\'t measure isn\'t asked for again', () async {
    final pc = FakePc();
    final book = make(pc).book;
    book.wantId('dddddddddd4');
    await book.ask();
    await book.ask();
    expect(pc.asked, hasLength(1));
  });

  test('a phone on its own measures ahead only what it has', () async {
    final pc = FakePc();
    final book = LoudnessBook(
      settings: settings,
      isOn: () => true,
      isPc: () => true,
      onlyHere: () => true,
      db: DatabaseService.at(p.join(dir.path, 'alone.db')),
      client: pc.client,
      settle: const Duration(hours: 1),
    );
    book.want([
      song('aaaaaaaaaa1', file: 'C:/a.opus'),
      song('bbbbbbbbbb2', file: '${Song.streamPrefix}bbbbbbbbbb2'),
    ]);
    book.wantId('cccccccccc3'); // playing now: any song
    await book.ask();
    expect(pc.asked.single['ids'], ['cccccccccc3', 'aaaaaaaaaa1']);
    book.dispose();
  });

  test(
    'a phone measures ahead a few at a time, and none out of sight',
    () async {
      final pc = FakePc();
      var visible = true;
      final book = LoudnessBook(
        settings: settings,
        isOn: () => true,
        isPc: () => true,
        onlyHere: () => true,
        onScreen: () => visible,
        db: DatabaseService.at(p.join(dir.path, 'few.db')),
        client: pc.client,
        settle: const Duration(hours: 1),
        retry: const Duration(milliseconds: 10),
        soonRetry: const Duration(hours: 1),
      );
      final ids = [for (var i = 0; i < 5; i++) 'aaaaaaaaaa$i'];
      pc.known.addAll({
        for (final id in ids) id: {'i': -9.0, 'peak': 0.0},
      });
      book.want([for (final id in ids) song(id, file: 'C:/$id.opus')]);

      visible = false; // hidden: only what plays, and it doesn't insist
      book.wantId('cccccccccc3');
      await book.ask();
      expect(pc.asked.single['ids'], ['cccccccccc3']);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(pc.asked, hasLength(1));

      visible = true; // back: three, and the rest by itself a little later
      await book.ask();
      expect(pc.asked[1]['ids'], ids.take(3));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(pc.asked[2]['ids'], ids.skip(3));
      expect(pc.asked, hasLength(3));
      book.dispose();
    },
  );

  test('a phone with its own server asks the PC for the PC\'s songs, and '
      'one that fails doesn\'t stop the other', () async {
    final own = await SettingsService.open(
      await DatabaseService.at(p.join(dir.path, 'two_s.db')).database,
    );
    await own.setApiUrl('http://100.64.0.5:43817');
    own.ownServer = true;
    final asked = <String, List<Object?>>{};
    var pcFails = false;
    final book = LoudnessBook(
      settings: own,
      isOn: () => true,
      isPc: () => true,
      onlyHere: () => true,
      onPc: (id) => id.startsWith('pc'),
      db: DatabaseService.at(p.join(dir.path, 'two.db')),
      client: MockClient((req) async {
        final ids = (jsonDecode(req.body) as Map)['ids'] as List;
        asked[req.url.host] = ids;
        if (pcFails && req.url.host != '127.0.0.1') {
          throw http.ClientException('off');
        }
        return http.Response(jsonEncode({'songs': {}, 'pending': ids}), 200);
      }),
      settle: const Duration(hours: 1),
      retry: const Duration(hours: 1),
      soonRetry: const Duration(hours: 1),
    );
    book.want([
      song('here0000001', file: 'C:/a.opus'),
      song('pchere00002', file: 'C:/b.opus'), // in both: measured here
      song('pconly00003', file: '${Song.streamPrefix}pconly00003'),
      song('stream00004', file: '${Song.streamPrefix}stream00004'),
    ]);
    await book.ask();
    final split = {
      '127.0.0.1': ['here0000001', 'pchere00002'],
      '100.64.0.5': ['pconly00003'],
    };
    expect(asked, split);

    asked.clear();
    pcFails = true;
    await book.ask();
    expect(asked, split);
    book.dispose();
  });

  test('a song playing now is asked for again soon, and taken when it '
      'comes', () async {
    final pc = FakePc()..measuring.add('ffffffffff6');
    final book = LoudnessBook(
      settings: settings,
      isOn: () => true,
      isPc: () => false,
      db: DatabaseService.at(p.join(dir.path, 'soon.db')),
      client: pc.client,
      settle: Duration.zero,
      retry: const Duration(hours: 1),
      soonRetry: const Duration(milliseconds: 20),
    );
    final measured = <String>{};
    book.onMeasured = measured.addAll;
    book.wantId('ffffffffff6');
    // Up to 5 s, not a fixed time: a busy PC takes longer.
    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 500 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    await until(() => pc.asked.length >= 2);
    expect(pc.asked.length, greaterThanOrEqualTo(2)); // not after 30 s
    pc
      ..measuring.clear()
      ..known['ffffffffff6'] = {'i': -5.6, 'peak': 2.1};
    await until(() => measured.isNotEmpty);
    expect(measured, {'ffffffffff6'});
    expect(book.gainFor('ffffffffff6'), closeTo(-8.4, 1e-9));
    final asked = pc.asked.length;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(pc.asked.length, asked); // done: no more asking
    book.dispose();
  });

  test('a song still not measured after a few tries goes to the slow '
      'pace', () async {
    final pc = FakePc()..measuring.add('gggggggggg7');
    final book = LoudnessBook(
      settings: settings,
      isOn: () => true,
      isPc: () => false,
      db: DatabaseService.at(p.join(dir.path, 'slow.db')),
      client: pc.client,
      settle: Duration.zero,
      retry: const Duration(hours: 1),
      soonRetry: const Duration(milliseconds: 5),
    );
    book.wantId('gggggggggg7');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(pc.asked, hasLength(8));
    book.dispose();
  });

  test('nothing is asked while the shared library is off', () async {
    final pc = FakePc();
    var on = false;
    final book = LoudnessBook(
      settings: settings,
      isOn: () => on,
      isPc: () => false,
      db: DatabaseService.at(p.join(dir.path, 'off.db')),
      client: pc.client,
      settle: Duration.zero,
    );
    book.wantId('eeeeeeeeee5');
    await book.ask();
    expect(pc.asked, isEmpty);
    on = true;
    await book.ask();
    expect(pc.asked, hasLength(1));
  });

  test('where the sound starts and stops: kept, and asked again for songs '
      'measured before it', () async {
    final pc = FakePc()
      ..known['aaaaaaaaaa1'] = {'i': -9.0, 'peak': 0.0}
      ..old.add('aaaaaaaaaa1')
      ..measuring.add('aaaaaaaaaa1');
    final (:book, :db) = make(pc);
    await book.load();
    final measured = <Set<String>>[];
    book.onMeasured = measured.add;
    book.want([song('aaaaaaaaaa1')]);
    await book.ask();
    expect(book.gainFor('aaaaaaaaaa1'), -5.0); // its loudness meanwhile
    expect(book.endsOf('aaaaaaaaaa1'), isNull);

    // The PC measured its silence: asked again, and taken.
    pc
      ..old.clear()
      ..measuring.clear()
      ..known['aaaaaaaaaa1'] = {
        'i': -9.0,
        'peak': 0.0,
        'start': 2.2,
        'end': 180.5,
      };
    await book.ask();
    expect(pc.asked, hasLength(2));
    expect(book.endsOf('aaaaaaaaaa1'), (start: 2.2, end: 180.5));
    expect(measured, [
      {'aaaaaaaaaa1'},
      {'aaaaaaaaaa1'},
    ]);

    // Kept, and not asked for again.
    final again = make(FakePc(), db: db).book;
    await again.load();
    expect(again.endsOf('aaaaaaaaaa1'), (start: 2.2, end: 180.5));
    again.want([song('aaaaaaaaaa1')]);
    await again.ask();
  });
}

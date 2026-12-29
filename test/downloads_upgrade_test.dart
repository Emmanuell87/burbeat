// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/data/util.dart';
import 'package:burbeat/features/downloads/state/downloads_upgrade.dart';
import 'package:burbeat/features/downloads/state/song_downloads.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/streaming/stream_songs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// "Downloads" each song again as [dir]/<id>.opus, or says YouTube has no
/// Opus for the ids in [noOpus].
class _Api extends DownloadService {
  _Api(this.dir);

  final Directory dir;
  final noOpus = <String>{};
  final asked = <String>[];

  @override
  Future<Song> download(
    String url, {
    void Function(double progress)? onProgress,
    DownloadCancel? cancel,
    bool replacing = false,
    String quality = 'high',
  }) async {
    final id = youtubeVideoId(url)!;
    asked.add('$id $quality');
    expect(replacing, isTrue);
    if (noOpus.contains(id)) throw NoBetterAudioException(id);
    final path = p.join(
      dir.path,
      quality == 'high' ? '$id.opus' : '$id.$quality.opus',
    );
    await File(path).writeAsBytes([1]);
    return Song(youtubeId: id, title: id, author: 'A', filePath: path);
  }
}

void main() {
  late Directory dir;
  late LibraryModel library;
  late _Api api;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dbDir = await Directory.systemTemp.createTemp('burbeat_upgrade_db_');
    await databaseFactory.setDatabasesPath(dbDir.path);
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('burbeat_upgrade_');
    final settings = await SettingsService.open(
      await DatabaseService().database,
    );
    library = LibraryModel(settings);
    api = _Api(dir);
  });

  tearDown(() => dir.delete(recursive: true));

  /// A song saved as [file] in [dir], in the database and the library.
  Future<Song> saved(String id, String file) async {
    final path = p.join(dir.path, file);
    await File(path).writeAsBytes([0]);
    final song = Song(youtubeId: id, title: id, author: 'A', filePath: path);
    final dbId = await DatabaseService().upsertSong(song);
    library.add(song.copyWith(id: dbId));
    return song;
  }

  test(
    'a download\'s quality comes from its name; not for files by hand',
    () async {
      await saved('aaaaaaaaaaa', 'aaaaaaaaaaa.m4a');
      await saved('bbbbbbbbbbb', 'bbbbbbbbbbb.opus');
      await saved('ggggggggggg', 'ggggggggggg.low.opus');
      await saved('lclmyfile01', 'My song.m4a');
      String? q(String id) => LibraryModel.downloadQualityOf(
        library.songs.firstWhere((s) => s.youtubeId == id),
      );
      expect(q('aaaaaaaaaaa'), 'm4a');
      expect(q('bbbbbbbbbbb'), 'high');
      expect(q('ggggggggggg'), 'low');
      expect(q('lclmyfile01'), isNull);
      expect(library.downloadsNotIn('high').map((s) => s.youtubeId), [
        'ggggggggggg',
        'aaaaaaaaaaa',
      ]);
    },
  );

  test('updating goes down too, and says what it frees', () async {
    final song = await saved('hhhhhhhhhhh', 'hhhhhhhhhhh.opus');
    await File(song.filePath).writeAsBytes(List.filled(400000, 0));
    // In the library with a duration: 10 s of Low is ~64 KB.
    library.remove(song);
    library.add(song.copyWith(duration: 10));
    final upgrade = DownloadsUpgrade(api, library, quality: () => 'low');
    expect(await upgrade.estimateSaving(), 400000 - 10 * (51000 ~/ 8));
    await upgrade.start();
    expect(api.asked, ['hhhhhhhhhhh low']);
    expect(library.fileOf('hhhhhhhhhhh'), endsWith('hhhhhhhhhhh.low.opus'));
    expect(File(song.filePath).existsSync(), isFalse);
    expect(upgrade.left, 0);
  });

  test('one song from its menu', () async {
    final song = await saved('iiiiiiiiiii', 'iiiiiiiiiii.m4a');
    final upgrade = DownloadsUpgrade(api, library, quality: () => 'normal');
    expect(upgrade.canUpdate(song), isTrue);
    expect(await upgrade.updateOne(song), contains('updated'));
    expect(library.fileOf('iiiiiiiiiii'), endsWith('iiiiiiiiiii.normal.opus'));
    final now = library.songs.firstWhere((s) => s.youtubeId == 'iiiiiiiiiii');
    expect(upgrade.canUpdate(now), isFalse);
  });

  test('updating brings each to Opus and deletes the m4a', () async {
    await saved('ccccccccccc', 'ccccccccccc.m4a');
    await saved('ddddddddddd', 'ddddddddddd.m4a');
    api.noOpus.add('ddddddddddd');
    final upgrade = DownloadsUpgrade(api, library);
    expect(upgrade.left, 2);

    await upgrade.start();

    expect(api.asked, ['ddddddddddd high', 'ccccccccccc high']); // newest first
    expect(library.fileOf('ccccccccccc'), endsWith('ccccccccccc.opus'));
    expect(File(p.join(dir.path, 'ccccccccccc.m4a')).existsSync(), isFalse);
    // No Opus: it keeps its file, counted as not updated.
    expect(library.fileOf('ddddddddddd'), endsWith('ddddddddddd.m4a'));
    expect(upgrade.skipped, 1);
    expect(upgrade.left, 1);
    final row = await DatabaseService().getByYoutubeId('ccccccccccc');
    expect(row?.filePath, endsWith('.opus'));
  });

  test(
    'the song playing waits; nothing while downloads aren\'t allowed',
    () async {
      await saved('eeeeeeeeeee', 'eeeeeeeeeee.m4a');
      var allowed = false;
      final upgrade = DownloadsUpgrade(
        api,
        library,
        allowed: () => allowed,
        busy: (s) => s.youtubeId == 'eeeeeeeeeee',
      );
      await upgrade.start();
      expect(api.asked, isEmpty);
      expect(upgrade.stoppedBecause, SongDownloads.mobileDataOffMessage);

      allowed = true;
      await upgrade.start();
      expect(api.asked, isEmpty); // playing
      expect(upgrade.skipped, 1);
    },
  );

  test('a queue\'s old copy of a song plays its new file', () async {
    final old = await saved('fffffffffff', 'fffffffffff.m4a');
    await DownloadsUpgrade(api, library).start();
    final streams = StreamSongs(settings: null, library: library);
    expect(streams.mediaFor(old), endsWith('fffffffffff.opus'));
  });
}

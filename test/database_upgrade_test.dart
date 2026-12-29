// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('a library from version 10 keeps its songs and lyrics', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_upgrade_');
    final path = '${dir.path}/songs.db';
    const id = 'abcdefghijk';

    // As version 10 left it: without the translations.
    final now = DatabaseService.at(path);
    await now.insertSong(
      Song(youtubeId: id, title: 'T', author: 'A', filePath: 'C:/a.opus'),
    );
    await now.saveSyncedLyrics(id, '[00:01.00]one');
    final raw = await now.database;
    await raw.execute('ALTER TABLE songs DROP COLUMN lyricsTranslation');
    await raw.setVersion(10);
    await raw.close();

    final db = DatabaseService.at(path);
    expect((await db.getAllSongs()).single.title, 'T');
    expect(await db.getSyncedLyrics(id), '[00:01.00]one');
    expect(await db.getLyricsTranslation(id), isNull);
    await db.saveLyricsTranslation(id, '{}');
    expect(await db.getLyricsTranslation(id), '{}');
    expect(await (await db.database).getVersion(), 11);
    await (await db.database).close();
  });
}

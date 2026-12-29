// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/database/database_location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late String from;
  late String to;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('burbeat_db_location_');
    from = p.join(root.path, 'old');
    to = p.join(root.path, 'new', 'data');
    await Directory(from).create();
  });

  tearDown(() => root.delete(recursive: true));

  Future<void> write(String dir, String name, String text) =>
      File(p.join(dir, name)).writeAsString(text);

  String read(String dir, String name) =>
      File(p.join(dir, name)).readAsStringSync();

  test('copies the database with its WAL files to a new folder', () async {
    await write(from, 'songs.db', 'main');
    await write(from, 'songs.db-wal', 'wal');
    await write(from, 'songs.db-shm', 'shm');

    expect(await copyLegacyDatabase(from: from, to: to), isTrue);
    expect(read(to, 'songs.db'), 'main');
    expect(read(to, 'songs.db-wal'), 'wal');
    expect(read(to, 'songs.db-shm'), 'shm');
    expect(File(p.join(to, 'songs.db.partial')).existsSync(), isFalse);
    // The old one stays as a backup.
    expect(read(from, 'songs.db'), 'main');
  });

  test('never overwrites a database already in the new folder', () async {
    await write(from, 'songs.db', 'old');
    await Directory(to).create(recursive: true);
    await write(to, 'songs.db', 'current');

    expect(await copyLegacyDatabase(from: from, to: to), isFalse);
    expect(read(to, 'songs.db'), 'current');
  });

  test('nothing to copy when there is no old database', () async {
    expect(await copyLegacyDatabase(from: from, to: to), isFalse);
    expect(Directory(to).existsSync(), isFalse);
  });

  test('same folder: nothing to do', () async {
    await write(from, 'songs.db', 'main');
    expect(await copyLegacyDatabase(from: from, to: from), isFalse);
  });
}

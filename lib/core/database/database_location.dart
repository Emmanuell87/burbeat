// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../utils/logging.dart';

/// The app database's file name (in the databases folder).
const String kDatabaseFile = 'songs.db';

/// Desktop: keeps the databases in the app's data folder
/// (%APPDATA%\Burbeat\Burbeat on Windows).
///
/// sqflite_common_ffi's default folder is relative to the working directory
/// (`.dart_tool/sqflite_common_ffi/databases`), so the library depended on
/// where the app was launched from: a double-clicked .exe started empty. A
/// database left in that old folder is copied over once (the old file stays
/// as a backup).
///
/// Call after `databaseFactory = databaseFactoryFfi`, before opening any
/// database.
Future<void> useAppDataFolderForDatabases() async {
  final legacy = await databaseFactory.getDatabasesPath();
  final folder = (await getApplicationSupportDirectory()).path;
  try {
    if (await copyLegacyDatabase(from: legacy, to: folder)) {
      logI('[DB] copied the database from $legacy to $folder');
    }
  } catch (e) {
    logW('[DB] could not copy the old database from $legacy: $e');
  }
  await databaseFactory.setDatabasesPath(folder);
}

/// Copies [name] (with its -wal/-shm files) from [from] to [to] when [to]
/// doesn't have it yet. Returns whether it copied.
///
/// The main file is written last, under a temporary name then renamed: if
/// the copy is interrupted, [to] still has no database and the next start
/// copies again.
@visibleForTesting
Future<bool> copyLegacyDatabase({
  required String from,
  required String to,
  String name = kDatabaseFile,
}) async {
  if (p.equals(p.normalize(from), p.normalize(to))) return false;
  final target = File(p.join(to, name));
  final source = File(p.join(from, name));
  if (await target.exists() || !await source.exists()) return false;

  await Directory(to).create(recursive: true);
  // The WAL holds recent writes not yet in the main file.
  for (final suffix in const ['-wal', '-shm']) {
    final file = File(p.join(from, '$name$suffix'));
    if (await file.exists()) await file.copy(p.join(to, '$name$suffix'));
  }
  final partial = await source.copy('${target.path}.partial');
  await partial.rename(target.path);
  return true;
}

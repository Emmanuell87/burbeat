// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/database/library_files.dart';
import '../../../core/l10n/language.dart';

/// Centralizes all filesystem decisions, especially for Android visibility.
class StoragePaths {
  /// User‑visible app folder when possible. On Windows the one SongsFolder
  /// chose ([LibraryFiles.root]).
  static Future<Directory> appDownloadsDir() async {
    if (Platform.isAndroid) {
      // Prefer Music/Burbeat so files are visible in file managers.
      final dirs = await getExternalStorageDirectories(
        type: StorageDirectory.music,
      );
      final base = (dirs?.isNotEmpty ?? false)
          ? dirs!.first
          : await getExternalStorageDirectory();
      final root = base ?? await getApplicationDocumentsDirectory();
      // The app's name before: a library from then stays where it is.
      final old = Directory(p.join(root.path, 'EmmaMusic'));
      if (await old.exists()) return old;
      return _ensure(p.join(root.path, 'Burbeat'));
    }
    if (Platform.isWindows) {
      final chosen = LibraryFiles.root;
      if (chosen == null) return _ensure((await oldWindowsDir()).path);
      try {
        return await _ensure(chosen);
      } on FileSystemException {
        // Its drive isn't there now. Never another folder instead: the
        // songs would end up split between the two.
        throw SongsFolderMissingException(chosen);
      }
    }
    if (Platform.isMacOS || Platform.isLinux) {
      final home = Platform.environment['HOME'] ?? '';
      final dl = Directory(p.join(home, 'Downloads'));
      final base = await dl.exists()
          ? dl
          : await getApplicationDocumentsDirectory();
      return _ensure(p.join(base.path, 'Burbeat'));
    }
    final docs = await getApplicationDocumentsDirectory();
    return _ensure(p.join(docs.path, 'Burbeat'));
  }

  /// Where Windows' songs went before the folder could be chosen:
  /// Downloads, which people empty.
  static Future<Directory> oldWindowsDir() async {
    final home = Platform.environment['USERPROFILE'] ?? '';
    final base =
        await getDownloadsDirectory() ?? Directory(p.join(home, 'Downloads'));
    return Directory(
      p.join(
        await base.exists() ? base.path : p.join(home, 'Documents'),
        'EmmaMusic',
      ),
    );
  }

  static String join(String a, String b) => p.join(a, b);

  static Future<Directory> _ensure(String path) async {
    final d = Directory(path);
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }
}

/// The songs folder can't be reached (its drive is unplugged).
class SongsFolderMissingException implements Exception {
  const SongsFolderMissingException(this.path);

  final String path;

  @override
  String toString() => tr.songsFolderMissing(path);
}

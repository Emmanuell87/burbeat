// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/database/database.service.dart';
import '../../../core/database/library_files.dart';
import '../../../core/database/settings_service.dart';
import '../../../core/l10n/language.dart';
import '../../../core/platform/disk_space.dart';
import '../../../core/platform/known_folders.dart';
import '../../../core/utils/logging.dart';
import '../../../core/utils/same_file.dart';
import '../../library/state/library_model.dart';
import '../../playlists/state/playlists_model.dart';
import '../data/storage_paths.dart';

/// Windows: the folder songs are saved in, and moving it.
///
/// Music\Burbeat unless the user picks another; a library from before stays
/// in Downloads\EmmaMusic. The folder is only the app's (it always makes its
/// own inside the one picked): uninstalling can delete it whole.
class SongsFolder extends ChangeNotifier {
  SongsFolder({
    required SettingsService settings,
    required LibraryModel library,
    required PlaylistsModel playlists,
    DatabaseService? db,
    this.onMoved,
    this.inUse,
    Future<int?> Function(String path)? freeSpace,
    String? musicDir,
  }) : _settings = settings,
       _library = library,
       _playlists = playlists,
       _db = db ?? DatabaseService(),
       _freeSpace = freeSpace ?? freeSpaceAt,
       _musicDir = musicDir;

  final SettingsService _settings;
  final LibraryModel _library;
  final PlaylistsModel _playlists;
  final DatabaseService _db;
  final Future<int?> Function(String path) _freeSpace;
  final String? _musicDir;

  /// Told once the library has the new paths (the queue takes them from it).
  void Function()? onMoved;

  /// Files not to delete yet: the song playing and its cover.
  final Set<String?> Function()? inUse;

  static const name = 'Burbeat';

  /// Its names before, lowercase.
  static const _before = {'emusic', 'emmamusic'};

  /// Tells the uninstaller where the songs are.
  static const noteFile = 'songs_folder.txt';

  /// Left to spare on the disk after moving there.
  static const _spare = 100 << 20;

  double? _progress;

  /// 0–1 while the songs move; null otherwise.
  double? get progress => _progress;

  String get path => LibraryFiles.root ?? '';

  /// The usual folder: the app's, inside the user's Music one.
  late final String usual = folderIn(_musicDir ?? windowsMusicDir());

  bool get isUsual => _key(path) == _key(usual);

  /// Decides the folder at startup, once: it's saved, so it never changes by
  /// itself (not even with its drive unplugged).
  static Future<void> prepare(
    SettingsService settings, {
    @visibleForTesting String? oldDir,
    @visibleForTesting String? musicDir,
    @visibleForTesting String? noteDir,
  }) async {
    var folder = settings.songsFolder;
    if (folder == null) {
      final old = Directory(
        oldDir ?? (await StoragePaths.oldWindowsDir()).path,
      );
      if (await old.exists() && !await old.list().isEmpty) {
        folder = old.path;
      } else {
        final music = musicDir ?? windowsMusicDir();
        folder = p.join(music, name);
      }
      await settings.setSongsFolder(folder);
      logI('[Songs] folder: $folder');
    }
    LibraryFiles.root = folder;
    await _note(folder, noteDir);
  }

  static Future<void> _note(String folder, [String? dir]) async {
    try {
      final base = dir ?? (await getApplicationSupportDirectory()).path;
      await File(
        p.join(base, noteFile),
      ).writeAsString(folder, encoding: utf8, flush: true);
    } catch (e) {
      logW('[Songs] noting the folder: $e');
    }
  }

  /// The app's folder inside the [picked] one.
  static String folderIn(String picked) {
    final last = p.basename(picked).toLowerCase();
    return last == name.toLowerCase() || _before.contains(last)
        ? p.normalize(picked)
        : p.join(p.normalize(picked), name);
  }

  static String _key(String path) => p.canonicalize(path);

  /// Moves every song (and cover) to the app's folder inside [picked].
  /// Returns why it couldn't, or null when it's done.
  ///
  /// They're copied first; then the folder changes, a single value (the
  /// library's paths are relative to it), and only then the originals go.
  /// Stopped at any point (a power cut), every song is still there.
  Future<String?> moveTo(
    String picked, {
    @visibleForTesting String? noteDir,
  }) async {
    if (_progress != null) return tr.alreadyMoving;
    final from = path, to = folderIn(picked);
    if (_key(from) == _key(to)) return tr.alreadyThere;
    if (p.isWithin(_key(from), _key(to))) {
      return tr.pickOutside;
    }
    _progress = 0;
    notifyListeners();
    try {
      if (!await Directory(from).exists() &&
          (await _db.filePaths()).any((f) => p.isWithin(from, f))) {
        return tr.currentFolderAway;
      }
      // Done at startup, unless it couldn't: a whole path wouldn't follow.
      await _db.makePathsRelative();
      final files = await _filesIn(from);
      var total = 0;
      for (final f in files) {
        total += await f.length();
      }
      await Directory(to).create(recursive: true);
      final free = await _freeSpace(to);
      if (free != null && free < total + _spare) {
        return tr.notEnoughSpace;
      }

      // What this move copied, by its place in the folder: its size.
      final copied = <String, int>{};
      var done = 0;
      Future<bool> copy(File f) async {
        final name = p.relative(f.path, from: from);
        final target = File(p.join(to, name));
        if (!copied.containsKey(name) &&
            await target.exists() &&
            !await sameFile(f, target)) {
          return false; // someone else's
        }
        copied[name] = await _copy(f, target.path);
        return true;
      }

      for (final f in files) {
        if (!await copy(f)) {
          return tr.sameNamesThere;
        }
        done += await f.length();
        _progress = total == 0 ? 1 : (done / total).clamp(0, 1);
        notifyListeners();
      }
      // A download may have finished meanwhile. The last look and the change
      // of folder have nothing in between.
      while (true) {
        final late = [
          for (final f
              in Directory(from).existsSync()
                  ? Directory(
                      from,
                    ).listSync(recursive: true, followLinks: false)
                  : const [])
            if (f is File &&
                copied[p.relative(f.path, from: from)] != f.lengthSync())
              f,
        ];
        if (late.isEmpty) break;
        for (final f in late) {
          if (!await copy(f)) return tr.couldntMoveRetry;
        }
      }
      LibraryFiles.root = to;
      try {
        await _settings.setSongsFolder(to);
      } catch (_) {
        LibraryFiles.root = from;
        rethrow;
      }
      logI('[Songs] moved ${copied.length} files from $from to $to');
      await _tidy(from, noteDir);
      return null;
    } catch (e) {
      logW('[Songs] moving to $to: $e');
      return tr.couldntMoveStay;
    } finally {
      _progress = null;
      notifyListeners();
    }
  }

  /// After the folder changed from [from]: what's in memory follows, and
  /// the originals go.
  Future<void> _tidy(String from, String? noteDir) async {
    try {
      await _settings.setOldSongsFolders([
        for (final old in _settings.oldSongsFolders)
          if (_key(old) != _key(from)) old,
        from,
      ]);
      await _note(path, noteDir);
      await _library.load();
      await _playlists.refresh();
      onMoved?.call();
    } catch (e) {
      logW('[Songs] after moving: $e');
    }
    await cleanUp();
  }

  static Future<List<File>> _filesIn(String dir) async {
    if (!await Directory(dir).exists()) return [];
    return [
      await for (final f in Directory(
        dir,
      ).list(recursive: true, followLinks: false))
        if (f is File) f,
    ];
  }

  /// Copies [file] to [target]; its size. Never seen half done: it's named
  /// at the end.
  static Future<int> _copy(File file, String target) async {
    await Directory(p.dirname(target)).create(recursive: true);
    final size = await file.length();
    final partial = await file.copy('$target.partial');
    if (await partial.length() < size) {
      throw FileSystemException('Incomplete copy', target);
    }
    await partial.rename(target);
    return size;
  }

  /// Deletes what the moves left in the old folders: only files the current
  /// one has too, and that nothing uses. What can't go now (the song
  /// playing) goes at the next start, however many moves came after.
  Future<void> cleanUp() async {
    final olds = _settings.oldSongsFolders;
    if (olds.isEmpty) return;
    try {
      if (!await Directory(path).exists()) return; // its drive is away
      final used = {
        for (final f in {...await _db.filePaths(), ...?inUse?.call()})
          if (f != null && p.isAbsolute(f)) _key(f),
      };
      final left = [
        for (final old in olds)
          if (_key(old) != _key(path) && !await _emptied(old, used)) old,
      ];
      await _settings.setOldSongsFolders(left);
    } catch (e) {
      logW('[Songs] cleaning $olds: $e');
    }
  }

  /// Whether nothing is left in [old] of what was moved from it.
  Future<bool> _emptied(String old, Set<String> used) async {
    try {
      // Its drive is away: when it's back.
      if (!await Directory(p.rootPrefix(old)).exists()) return false;
      var all = true;
      for (final f in await _filesIn(old)) {
        if (p.isWithin(_key(path), _key(f.path))) continue; // the library's
        final copy = File(p.join(path, p.relative(f.path, from: old)));
        if (used.contains(_key(f.path)) ||
            !await copy.exists() ||
            !await sameFile(f, copy)) {
          all = false;
          continue;
        }
        try {
          await f.delete();
        } on FileSystemException {
          all = false; // open
        }
      }
      await _dropEmpty(Directory(old));
      return all;
    } catch (e) {
      logW('[Songs] cleaning $old: $e');
      return false;
    }
  }

  /// Deletes [dir] and the folders in it that have nothing.
  static Future<void> _dropEmpty(Directory dir) async {
    if (!await dir.exists()) return;
    for (final d in await dir.list(followLinks: false).toList()) {
      if (d is Directory) await _dropEmpty(d);
    }
    if (await dir.list().isEmpty) await dir.delete();
  }
}

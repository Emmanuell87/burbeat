// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:path/path.dart' as p;

import '../models/song.dart';

/// How the database keeps files: the songs folder once ([root]) and each
/// file relative to it ("abc.opus", "covers/x.jpg"), so the folder can move
/// without touching any song.
///
/// Only the database knows: everywhere else paths are whole. Anything out of
/// the folder (covers in the cache), web addresses and streamed songs are
/// kept as they are.
class LibraryFiles {
  const LibraryFiles._();

  /// The songs folder, set at startup before the library is read. Null
  /// (tests): paths go in and out as they are.
  static String? root;

  /// What the database keeps for the file at [path].
  static String? toStored(String? path) {
    final base = root;
    if (base == null || path == null || !p.isAbsolute(path)) return path;
    if (!p.isWithin(base, path)) return path;
    // The same on every system.
    return p.split(p.relative(path, from: base)).join('/');
  }

  /// The whole path of what the database keeps.
  static String? toFull(String? stored) {
    final base = root;
    if (base == null || stored == null || stored.isEmpty) return stored;
    if (p.isAbsolute(stored) ||
        stored.startsWith(Song.streamPrefix) ||
        stored.startsWith(_web)) {
      return stored;
    }
    return p.joinAll([base, ...stored.split('/')]);
  }

  static final _web = RegExp('https?://');
}

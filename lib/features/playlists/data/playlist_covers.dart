// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import '../../../core/utils/logging.dart';
import '../../downloads/data/storage_paths.dart';

/// The images users pick for their playlists' covers: each one is copied
/// into the app's folder, so the original can go.
class PlaylistCovers {
  const PlaylistCovers();

  /// Lets the user pick an image; its path, or null if they cancelled.
  Future<String?> pick() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    return file?.path;
  }

  /// Copies [source] as [playlistId]'s cover; the copy's path. Named by the
  /// time, so an image shown before (and kept in memory) isn't reused.
  Future<String> save(int playlistId, String source) async {
    final base = await StoragePaths.appDownloadsDir();
    final dir = Directory(p.join(base.path, 'covers'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final ext = p.extension(source).toLowerCase();
    final name =
        'playlist_${playlistId}_${DateTime.now().millisecondsSinceEpoch}'
        '${ext.isEmpty ? '.jpg' : ext}';
    final copy = await File(source).copy(p.join(dir.path, name));
    return copy.path;
  }

  /// Deletes a cover [save] made, if it's still there.
  Future<void> delete(String? path) async {
    if (path == null) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (e) {
      logW('[Covers] could not delete $path: $e');
    }
  }
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'dart:typed_data';

import '../../../core/l10n/language.dart';
import '../../../core/models/playlist.dart';

/// A file that isn't a library backup, or one this version can't read.
/// [message] is for the user.
class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A song in a backup: what's needed to download it again and leave it as
/// it was.
class BackupSong {
  const BackupSong({
    required this.id,
    required this.title,
    required this.author,
    this.lyrics,
  });

  /// Its YouTube id (see [isLocalImport]).
  final String id;
  final String title;
  final String author;

  /// Synced lyrics (LRC), if they had been found.
  final String? lyrics;

  /// Added from an audio file, not downloaded: a backup can't bring it back.
  bool get isLocalImport => id.startsWith('lcl');

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'author': author,
    if (lyrics != null) 'lyrics': lyrics,
  };

  /// Null if it has no usable id.
  static BackupSong? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = _text(json['id']);
    if (id == null || !RegExp(r'^[\w-]{6,}$').hasMatch(id)) return null;
    return BackupSong(
      id: id,
      title: _text(json['title']) ?? 'Unknown',
      author: _text(json['author']) ?? 'Unknown',
      lyrics: _text(json['lyrics']),
    );
  }
}

class BackupPlaylist {
  const BackupPlaylist({
    required this.name,
    required this.createdAt,
    required this.songIds,
    this.description,
  });

  final String name;
  final DateTime createdAt;

  /// Its cover image isn't kept: the file is only the list.
  final String? description;

  /// In the playlist's order.
  final List<String> songIds;
}

/// The library as a list, without the audio: songs (oldest first) and
/// playlists. The same file works on the phone and on desktop.
class LibraryBackup {
  const LibraryBackup({required this.songs, required this.playlists});

  static const _kind = 'burbeat-library';

  /// What backups said before the app had its name.
  static const _oldKind = 'emma-music-library';
  static const _version = 1;

  final List<BackupSong> songs;
  final List<BackupPlaylist> playlists;

  Uint8List encode(DateTime now) => utf8.encode(
    jsonEncode({
      'kind': _kind,
      'version': _version,
      'exportedAt': now.toIso8601String(),
      'songs': [for (final s in songs) s.toJson()],
      'playlists': [
        for (final p in playlists)
          {
            'name': p.name,
            'createdAt': p.createdAt.millisecondsSinceEpoch,
            if (p.description != null) 'description': p.description,
            'songs': p.songIds,
          },
      ],
    }),
  );

  /// Reads a backup file; throws [BackupFormatException]. Entries it can't
  /// use are skipped.
  factory LibraryBackup.decode(List<int> bytes) {
    final notABackup = BackupFormatException(tr.notABackup);
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw notABackup;
    }
    if (json is! Map) throw notABackup;
    if (json['kind'] != _kind && json['kind'] != _oldKind) throw notABackup;
    final version = json['version'];
    if (version is! int) throw notABackup;
    if (version > _version) {
      throw BackupFormatException(tr.newerBackup);
    }

    final songs = <String, BackupSong>{};
    for (final entry in _list(json['songs'])) {
      final song = BackupSong.tryParse(entry);
      if (song != null) songs.putIfAbsent(song.id, () => song);
    }
    return LibraryBackup(
      songs: songs.values.toList(),
      playlists: [
        for (final entry in _list(json['playlists']))
          if (entry is Map)
            if (_text(entry['name']) case final name?)
              BackupPlaylist(
                name: name,
                createdAt: switch (entry['createdAt']) {
                  final int ms when ms.abs() <= _maxMs =>
                    DateTime.fromMillisecondsSinceEpoch(ms),
                  _ => DateTime.now(),
                },
                description: switch (_text(entry['description'])) {
                  final d? when d.length > Playlist.maxDescription =>
                    d.substring(0, Playlist.maxDescription),
                  final d => d,
                },
                songIds: {
                  for (final id in _list(entry['songs']))
                    if (songs.containsKey(id)) id! as String,
                }.toList(),
              ),
      ],
    );
  }

  /// The furthest a [DateTime] goes.
  static const _maxMs = 8640000000000000;
}

List<Object?> _list(Object? json) => json is List ? json : const [];

/// Trimmed; null if it isn't text or is empty.
String? _text(Object? json) {
  final text = json is String ? json.trim() : '';
  return text.isEmpty ? null : text;
}

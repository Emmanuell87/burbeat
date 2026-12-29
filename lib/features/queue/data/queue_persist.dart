// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/database/settings_service.dart';

/// Serializable snapshot of the full queue state (no position — saved separately).
class QueueSnapshot {
  final List<Map<String, dynamic>> baseOriginal;
  final List<Map<String, dynamic>> baseActive;
  final int baseIndex;
  final List<Map<String, dynamic>> upNext;
  final Map<String, dynamic>? currentSong;
  final bool currentFromUpNext;
  final bool shuffle;
  final int repeatIndex;

  /// Where the base queue came from ("Playlist" + its name), if known.
  final String? fromKind;
  final String? fromName;

  const QueueSnapshot({
    required this.baseOriginal,
    required this.baseActive,
    required this.baseIndex,
    required this.upNext,
    required this.currentSong,
    required this.currentFromUpNext,
    required this.shuffle,
    required this.repeatIndex,
    this.fromKind,
    this.fromName,
  });

  /// The same snapshot, saying where the base queue came from.
  QueueSnapshot withSource({String? kind, String? name}) => QueueSnapshot(
    baseOriginal: baseOriginal,
    baseActive: baseActive,
    baseIndex: baseIndex,
    upNext: upNext,
    currentSong: currentSong,
    currentFromUpNext: currentFromUpNext,
    shuffle: shuffle,
    repeatIndex: repeatIndex,
    fromKind: kind,
    fromName: name,
  );

  Map<String, dynamic> toJson() => {
    'baseOriginal': baseOriginal,
    'baseActive': baseActive,
    'baseIndex': baseIndex,
    'upNext': upNext,
    'currentSong': currentSong,
    'currentFromUpNext': currentFromUpNext,
    'shuffle': shuffle,
    'repeatIndex': repeatIndex,
    if (fromKind != null) 'fromKind': fromKind,
    if (fromName != null) 'fromName': fromName,
  };

  factory QueueSnapshot.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> toList(dynamic v) =>
        (v as List?)
            ?.whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList() ??
        [];

    Map<String, dynamic>? toMap(dynamic v) =>
        v is Map ? v.cast<String, dynamic>() : null;

    return QueueSnapshot(
      baseOriginal: toList(json['baseOriginal']),
      baseActive: toList(json['baseActive']),
      baseIndex: json['baseIndex'] as int? ?? -1,
      upNext: toList(json['upNext']),
      currentSong: toMap(json['currentSong']),
      currentFromUpNext: json['currentFromUpNext'] as bool? ?? false,
      shuffle: json['shuffle'] as bool? ?? false,
      repeatIndex: json['repeatIndex'] as int? ?? 0,
      fromKind: json['fromKind'] as String?,
      fromName: json['fromName'] as String?,
    );
  }
}

/// Saves and loads the queue snapshot in the settings.
class QueuePersist {
  static Future<void> save(SettingsService settings, QueueSnapshot snap) async {
    try {
      await settings.setQueueSnapshot(jsonEncode(snap.toJson()));
    } catch (_) {
      // Persistence failure is non-fatal.
    }
  }

  static Future<QueueSnapshot?> load(SettingsService settings) async {
    try {
      final raw = settings.queueSnapshot;
      if (raw == null || raw.isEmpty) return null;
      return QueueSnapshot.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear(SettingsService settings) =>
      settings.setQueueSnapshot(null);

  /// A song as the queue is saved: by its id, never where its file is (the
  /// library knows). Its name goes too, in case it leaves the library.
  static Map<String, dynamic> songToMap(Song s) {
    final map = s.toMap();
    if (s.isStream) return map;
    return map
      ..remove('filePath')
      ..remove('thumbnailUrl');
  }

  /// The song [map] was saved for: the library's ([find]), if it has it;
  /// else streamed. Null if there's no way to play it: a file of the user's
  /// that's gone, or something unreadable.
  static Song? songFrom(
    Map<String, dynamic> map,
    Song? Function(String youtubeId)? find,
  ) {
    try {
      final id = map['youtubeId'] as String;
      if (find?.call(id) case final song?) return song;
      // Saved before the paths were left out.
      if (map['filePath'] != null) return Song.fromMap(map);
      final streamed = Song.stream(
        youtubeId: id,
        title: map['title'] as String,
        author: map['author'] as String,
        duration: (map['duration'] as num?)?.toInt() ?? 0,
      );
      return streamed.isLocalImport ? null : streamed;
    } catch (_) {
      return null;
    }
  }
}

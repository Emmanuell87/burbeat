// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

class Song {
  /// AUTOINCREMENT in DB. Null when not yet persisted.
  final int? id;

  /// UNIQUE YouTube video id (11 chars typically).
  final String youtubeId;

  /// Local/pretty title for UI.
  final String title;

  /// Artist/author name.
  final String author;

  /// Absolute local audio path; for a song heard by streaming,
  /// `stream:<youtubeId>` (see [isStream]).
  final String filePath;

  /// Optional single best artwork URL or local path.
  final String? thumbnailUrl;

  /// Duration in seconds (0 if unknown).
  final int duration;

  const Song._({
    this.id,
    required this.youtubeId,
    required this.title,
    required this.author,
    required this.filePath,
    this.thumbnailUrl,
    this.duration = 0,
  });

  /// Main constructor with normalization & basic validation.
  factory Song({
    int? id,
    required String youtubeId,
    required String title,
    required String author,
    required String filePath,
    String? thumbnailUrl,
    int duration = 0,
  }) {
    final yt = youtubeId.trim();
    final tt = title.trim();
    final au = author.trim();
    final fp = filePath.trim();
    final th = thumbnailUrl?.trim();

    assert(yt.isNotEmpty, 'youtubeId must not be empty');
    assert(tt.isNotEmpty, 'title must not be empty');
    assert(au.isNotEmpty, 'author must not be empty');
    assert(fp.isNotEmpty, 'filePath must not be empty');
    assert(id == null || id > 0, 'id must be positive when provided');

    // Optional: light YouTube ID shape check (kept len>=6 to avoid over-strictness)
    assert(yt.length >= 6, 'youtubeId looks too short');

    return Song._(
      id: id,
      youtubeId: yt,
      title: tt,
      author: au,
      filePath: fp,
      thumbnailUrl: th,
      duration: duration,
    );
  }

  /// A song heard by streaming: not in the library, its audio comes from
  /// the server (its address is built when it plays, so a saved queue
  /// survives a new server address). [thumbnailUrl] is still a local file.
  factory Song.stream({
    required String youtubeId,
    required String title,
    required String author,
    String? thumbnailUrl,
    int duration = 0,
  }) => Song(
    youtubeId: youtubeId,
    title: title.trim().isEmpty ? 'Unknown' : title,
    author: author.trim().isEmpty ? 'Unknown' : author,
    filePath: '$streamPrefix$youtubeId',
    thumbnailUrl: thumbnailUrl,
    duration: duration,
  );

  /// [filePath]'s start for a song heard by streaming.
  static const streamPrefix = 'stream:';

  /// Heard by streaming (not downloaded).
  bool get isStream => filePath.startsWith(streamPrefix);

  Song copyWith({
    int? id,
    String? youtubeId,
    String? title,
    String? author,
    String? filePath,
    String? thumbnailUrl,
    int? duration,
  }) {
    return Song(
      id: id ?? this.id,
      youtubeId: (youtubeId ?? this.youtubeId).trim(),
      title: (title ?? this.title).trim(),
      author: (author ?? this.author).trim(),
      filePath: (filePath ?? this.filePath).trim(),
      thumbnailUrl: thumbnailUrl?.trim() ?? this.thumbnailUrl,
      duration: duration ?? this.duration,
    );
  }

  /// When inserting you can omit the id: includeId=false.
  Map<String, Object?> toMap({bool includeId = true}) => {
    if (includeId) 'id': id,
    'youtubeId': youtubeId,
    'title': title,
    'author': author,
    'filePath': filePath,
    'thumbnailUrl': thumbnailUrl,
    'duration': duration,
  };

  /// Strict parser: throws [FormatException] if required fields are missing/empty.
  factory Song.fromMap(Map<String, dynamic> map) {
    T req<T>(String k) {
      if (!map.containsKey(k) || map[k] == null) {
        throw FormatException('Missing required field: $k');
      }
      return map[k] as T;
    }

    String reqStr(String k) {
      final v = (req<Object?>(k)).toString().trim();
      if (v.isEmpty) throw FormatException('Empty required string: $k');
      return v;
    }

    return Song(
      id: map['id'] is int ? map['id'] as int : (map['id'] as num?)?.toInt(),
      youtubeId: reqStr('youtubeId'),
      title: reqStr('title'),
      author: reqStr('author'),
      filePath: reqStr('filePath'),
      thumbnailUrl: (map['thumbnailUrl'] as String?)?.trim(),
      duration: (map['duration'] as num?)?.toInt() ?? 0,
    );
  }

  bool get hasId => id != null;

  /// True when this song was imported from a local file (not downloaded from YouTube).
  /// Local imports use a youtubeId prefixed with 'lcl'.
  bool get isLocalImport => youtubeId.startsWith('lcl');

  @override
  String toString() =>
      'Song(id: $id, youtubeId: $youtubeId, title: $title, author: $author)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Song &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          youtubeId == other.youtubeId;

  @override
  int get hashCode => Object.hash(id, youtubeId);
}

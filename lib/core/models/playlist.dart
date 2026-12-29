// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

class Playlist {
  final int? id;
  final String name;
  final DateTime createdAt;
  final int? songCount;

  /// What the user wrote about it; null if nothing.
  final String? description;

  /// The image the user picked for its cover (a copy in the app's folder);
  /// null: the cover is made from its songs' artwork.
  final String? coverPath;

  /// The longest [description] allowed.
  static const maxDescription = 300;

  /// Artwork (local path or URL) of up to [maxCoverArt] distinct songs, in
  /// playlist order — used to build the cover. Not a DB column.
  final List<String> coverArt;

  static const maxCoverArt = 4;

  /// What its cover shows: the picked image, or its songs' artwork.
  List<String> get coverImages => coverPath == null ? coverArt : [coverPath!];

  const Playlist._({
    this.id,
    required this.name,
    required this.createdAt,
    this.songCount,
    this.description,
    this.coverPath,
    this.coverArt = const [],
  });

  factory Playlist({
    int? id,
    required String name,
    DateTime? createdAt,
    int? songCount,
    String? description,
    String? coverPath,
    List<String> coverArt = const [],
  }) {
    final n = name.trim();
    assert(n.isNotEmpty, 'name must not be empty');
    final d = description?.trim();
    return Playlist._(
      id: id,
      name: n,
      createdAt: createdAt ?? DateTime.now(),
      songCount: songCount,
      description: d == null || d.isEmpty ? null : d,
      coverPath: coverPath == null || coverPath.isEmpty ? null : coverPath,
      coverArt: coverArt,
    );
  }

  Playlist copyWith({
    int? id,
    String? name,
    int? songCount,
    List<String>? coverArt,
  }) => Playlist(
    id: id ?? this.id,
    name: name ?? this.name,
    createdAt: createdAt,
    songCount: songCount ?? this.songCount,
    description: description,
    coverPath: coverPath,
    coverArt: coverArt ?? this.coverArt,
  );

  /// With these details (null [description] or [coverPath]: none).
  Playlist withDetails({
    required String name,
    required String? description,
    required String? coverPath,
  }) => Playlist(
    id: id,
    name: name,
    createdAt: createdAt,
    songCount: songCount,
    description: description,
    coverPath: coverPath,
    coverArt: coverArt,
  );

  factory Playlist.fromMap(Map<String, dynamic> map) => Playlist(
    id: map['id'] as int?,
    name: (map['name'] as String).trim(),
    createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int),
    songCount: map['songCount'] as int?,
    description: map['description'] as String?,
    coverPath: map['coverPath'] as String?,
  );

  Map<String, Object?> toMap({bool includeId = true}) => {
    if (includeId && id != null) 'id': id,
    'name': name,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'description': description,
    'coverPath': coverPath,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Playlist && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Playlist(id: $id, name: $name)';
}

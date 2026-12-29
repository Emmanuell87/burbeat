// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import '../../../core/l10n/language.dart';

class SearchResult {
  final String youtubeId;
  final String title;
  final String author;
  final int duration;
  final String? thumbnailUrl;
  final int? viewCount;

  /// How many times it was played, as YouTube Music words it ("2.4B
  /// plays"); only for the songs suggested while typing.
  final String? plays;

  const SearchResult({
    required this.youtubeId,
    required this.title,
    required this.author,
    required this.duration,
    this.thumbnailUrl,
    this.viewCount,
    this.plays,
  });

  factory SearchResult.fromJson(Map<String, dynamic> json) => SearchResult(
    youtubeId: json['youtube_id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    author: json['author'] as String? ?? '',
    duration: (json['duration'] as num?)?.toInt() ?? 0,
    thumbnailUrl: (json['thumbnail_url'] as String?)?.isNotEmpty == true
        ? json['thumbnail_url'] as String
        : null,
    viewCount: (json['view_count'] as num?)?.toInt(),
    plays: (json['plays'] as String?)?.isNotEmpty == true
        ? json['plays'] as String
        : null,
  );

  String get durationFormatted {
    if (duration <= 0) return '';
    final m = duration ~/ 60;
    final s = duration % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  String get viewCountFormatted {
    final v = viewCount;
    if (v == null || v <= 0) return '';
    if (v >= 1000000)
      return tr.playsShort('${(v / 1000000).toStringAsFixed(1)}M');
    if (v >= 1000) return tr.playsShort('${v ~/ 1000}K');
    return tr.plays(v);
  }
}

/// A whole album or playlist a pasted link points to: its name and songs
/// (in order), as the server read them from YouTube Music.
class LinkCollection {
  const LinkCollection({
    required this.isAlbum,
    required this.title,
    required this.author,
    this.thumbnailUrl,
    this.year,
    required this.songs,
  });

  factory LinkCollection.fromJson(Map<String, dynamic> json) => LinkCollection(
    isAlbum: json['kind'] == 'album',
    title: json['title'] as String? ?? '',
    author: json['author'] as String? ?? '',
    thumbnailUrl: switch (json['thumbnail_url']) {
      final String url when url.isNotEmpty => url,
      _ => null,
    },
    year: json['year'] as String?,
    songs: [
      for (final s in json['songs'] as List? ?? const [])
        SearchResult.fromJson(s as Map<String, dynamic>),
    ],
  );

  final bool isAlbum;
  final String title;
  final String author;
  final String? thumbnailUrl;
  final String? year;
  final List<SearchResult> songs;

  /// "Album" or "Playlist", as the queue keeps where it comes from.
  String get kind => isAlbum ? 'Album' : 'Playlist';

  /// The same, in the app's language.
  String get kindShown => isAlbum ? tr.album : tr.playlist;
}

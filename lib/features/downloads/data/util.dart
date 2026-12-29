// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

/// Simple helpers intentionally kept tiny and dependency‑free.
final _videoIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

/// The video ID of a link to a *single* YouTube or YouTube Music video, or
/// null for anything else: playlists, albums, channels, other sites.
///
/// Accepted: `…youtube.com/watch?v=ID` (any subdomain, so also
/// music.youtube.com; extra params like `&list=` are ignored),
/// `youtu.be/ID`, and `youtube.com/shorts|live|embed/ID`. The scheme is
/// optional.
String? youtubeVideoId(String url) {
  var text = url.trim();
  if (!text.contains('://')) text = 'https://$text';
  final uri = Uri.tryParse(text);
  if (uri == null) return null;

  final host = uri.host.toLowerCase();
  final segments = uri.pathSegments;
  String? id;
  if (host == 'youtu.be') {
    id = segments.isNotEmpty ? segments.first : null;
  } else if (host == 'youtube.com' || host.endsWith('.youtube.com')) {
    if (uri.path == '/watch') {
      id = uri.queryParameters['v'];
    } else if (segments.length >= 2 &&
        const {'shorts', 'live', 'embed'}.contains(segments.first)) {
      id = segments[1];
    }
  }
  return id != null && _videoIdPattern.hasMatch(id) ? id : null;
}

/// Canonical watch URL for a single-video link (see [youtubeVideoId]), or
/// null if [url] isn't one.
String? normalizeWatchUrl(String url) {
  final id = youtubeVideoId(url);
  return id == null ? null : 'https://www.youtube.com/watch?v=$id';
}

final _listIdPattern = RegExp(r'^[A-Za-z0-9_-]{10,80}$');

/// The album or playlist a link points to, or null: `…/playlist?list=ID`
/// (YouTube or YouTube Music; albums are `OLAK5uy_…` lists) or a YouTube
/// Music album page (`music.youtube.com/browse/MPREb_…`).
///
/// A `watch` link stays a song even with `&list=` (a song shared from a
/// list), and mixes (`RD…`) aren't lists to keep.
String? youtubeListId(String url) {
  var text = url.trim();
  if (!text.contains('://')) text = 'https://$text';
  final uri = Uri.tryParse(text);
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  if (host != 'youtube.com' && !host.endsWith('.youtube.com')) return null;
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  String? id;
  if (uri.path == '/playlist') {
    id = uri.queryParameters['list'];
  } else if (segments.length == 2 &&
      segments[0] == 'browse' &&
      segments[1].startsWith('MPREb_')) {
    id = segments[1];
  }
  if (id == null || !_listIdPattern.hasMatch(id) || id.startsWith('RD')) {
    return null;
  }
  return id;
}

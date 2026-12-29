// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/database/settings_service.dart';
import '../../core/network/api_client.dart';
import '../../core/config/app_config.dart';
import '../../core/models/song.dart';
import '../../core/network/youtube_refusal.dart';
import '../../core/utils/logging.dart';
import '../../core/utils/text_search.dart';
import '../library/state/library_model.dart';
import '../search/models/search_result.dart';
import '../settings/state/playback_settings.dart';

/// Songs heard without downloading them: the server ("/play") fetches the
/// audio from YouTube and serves it while it arrives.
///
/// A song from a search becomes a [Song.stream] with its cover saved on the
/// device (so every view that shows covers works as with downloads), or the
/// library's own song when it's already downloaded. The server is told to
/// start fetching as soon as the song is picked, and the next song of the
/// queue is fetched ahead ([prefetch]), so it starts at once.
/// The songs the server keeps for streaming: bytes used, its limit, and
/// the least ([min]) and most ([top]) the limit may be.
typedef ServerCache = ({int used, int max, int min, int top});

class StreamSongs {
  StreamSongs({
    required SettingsService? settings,
    required LibraryModel library,
    http.Client? client,
    Future<Directory> Function()? coversDir,
    PlaybackSettings? prefs,
  }) : _settings = settings,
       _prefs = prefs,
       _library = library,
       _client = client ?? ApiClient(settings),
       _coversDir = coversDir ?? _defaultCoversDir;

  final SettingsService? _settings;

  /// The quality to stream in and the covers' size, as Settings and the
  /// network say now. Without it: high, large covers.
  final PlaybackSettings? _prefs;
  final LibraryModel _library;
  final http.Client _client;
  final Future<Directory> Function() _coversDir;

  /// Songs the server was asked for lately, and when (asked again after a
  /// while: its cache may have dropped them).
  final _asked = <String, DateTime>{};

  /// The web address of each streamed song's cover (the downloads list
  /// shows it if the song is downloaded later).
  final _coverUrls = <String, String>{};

  /// The web address of [youtubeId]'s cover, if it was streamed from a
  /// search in this session.
  String? coverUrlOf(String youtubeId) => _coverUrls[youtubeId];

  /// Covers kept for streamed songs; the oldest go beyond this.
  static const maxCovers = 300;
  static const _askAgainAfter = Duration(minutes: 30);

  String get _api => _settings?.apiUrl ?? AppConfig.apiUrl;

  String get _quality => (_prefs?.streamQuality ?? StreamQuality.high).name;

  /// A song of the shared library that isn't downloaded here: its recent
  /// copy or the PC's (null: neither), as [LibrarySync.sourceFor] gives it.
  String? Function(String youtubeId)? fromPc;

  /// Where the player reads [song] from: its file here (where the library
  /// has it now: it may have been brought up to Opus since the queue took
  /// it, or downloaded since); else the PC's copy (shared library); else
  /// the server streams it (in the quality Settings choose now).
  String mediaFor(Song song) {
    final file = _library.fileOf(song.youtubeId);
    if (file != null && !file.startsWith(Song.streamPrefix)) return file;
    if (!song.isStream) return song.filePath;
    if (fromPc?.call(song.youtubeId) case final there?) return there;
    final url = urlFor(_api, song.youtubeId, quality: _quality);
    return ApiClient.withKey(url, ApiClient.keyFor(_settings, Uri.parse(url)));
  }

  /// The server's address for a song's audio.
  static String urlFor(
    String api,
    String youtubeId, {
    String quality = 'high',
  }) => '$api/play/$youtubeId?quality=$quality';

  /// The song to play for a search result: the downloaded one if it's in
  /// the library, else a streamed one (the server starts fetching it now).
  ///
  /// [later]: it plays after others (a radio's), so the server isn't asked
  /// for it yet (the queue asks for the next one), and its cover is the
  /// one it came with in its largest size (a radio's are album covers
  /// already, or a music video's frame: the server has nothing better).
  Future<Song> songFor(SearchResult result, {bool later = false}) async {
    final id = result.youtubeId;
    for (final s in _library.songs) {
      if (s.youtubeId == id) return s;
    }
    if (!later) prefetch(id);
    final url = result.thumbnailUrl;
    if (url != null) _coverUrls[id] = url;
    final cover = await _cover(id, url, askServer: !later);
    return Song.stream(
      youtubeId: id,
      title: result.title,
      author: result.author,
      thumbnailUrl: cover,
      duration: result.duration,
    );
  }

  /// Songs like [youtubeId] to play after it (what YouTube Music lines up
  /// after a song), as songs ready to queue: downloaded ones from the
  /// library, the rest streamed, with their covers saved. Empty if the
  /// server has none.
  Future<List<Song>> radioFor(String youtubeId) async =>
      _songsFor(await _radioResults(youtubeId));

  /// Songs like those of a [list], to play after it: the radios of some of
  /// its songs ([seeds]) taking turns, without what the list has already
  /// (other versions of its songs neither) nor repeats. As [radioFor].
  Future<List<Song>> radioForList(
    List<String> seeds, {
    required List<Song> list,
    int limit = 25,
  }) async {
    final radios = await Future.wait(seeds.map(_radioResults));
    final ids = {for (final s in list) s.youtubeId};
    final names = {for (final s in list) _nameKey(s.title, s.author)};
    final mixed = <SearchResult>[];
    final longest = radios.fold(0, (n, r) => max(n, r.length));
    for (var i = 0; i < longest; i++) {
      for (final radio in radios) {
        if (i >= radio.length || mixed.length == limit) continue;
        final r = radio[i];
        if (!ids.add(r.youtubeId)) continue;
        if (!names.add(_nameKey(r.title, r.author))) continue;
        mixed.add(r);
      }
    }
    return _songsFor(mixed);
  }

  /// A song's name without what tells its versions apart ("(Live)",
  /// "[Remastered]").
  static String _nameKey(String title, String author) {
    final bare = title.replaceAll(RegExp(r'\s*[(\[][^)\]]*[)\]]'), '').trim();
    return '${foldForSearch(bare.isEmpty ? title : bare)}|'
        '${foldForSearch(author)}';
  }

  /// What the server's radio of [youtubeId] answers; empty without one.
  Future<List<SearchResult>> _radioResults(String youtubeId) async {
    try {
      final r = await _client
          .get(Uri.parse('$_api/radio/$youtubeId'))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) {
        logW('[Stream] radio of $youtubeId: ${r.statusCode}');
        return const [];
      }
      return [
        for (final j in jsonDecode(utf8.decode(r.bodyBytes)) as List)
          SearchResult.fromJson(j as Map<String, dynamic>),
      ];
    } catch (e) {
      logW('[Stream] radio of $youtubeId failed: $e');
      return const [];
    }
  }

  /// [results] as songs to play later, in the same order.
  Future<List<Song>> _songsFor(List<SearchResult> results) async {
    // A few covers at a time: all at once would hold up the song playing.
    final songs = List<Song?>.filled(results.length, null);
    var next = 0;
    Future<void> worker() async {
      while (next < results.length) {
        final i = next++;
        songs[i] = await songFor(results[i], later: true);
      }
    }

    await Future.wait([for (var w = 0; w < 6; w++) worker()]);
    return songs.whereType<Song>().toList();
  }

  /// Asks the server to have [youtubeId] ready (it fetches it in the
  /// background). Best effort: a failure only means it starts later.
  void prefetch(String youtubeId) {
    final quality = _quality;
    final key = '$youtubeId.$quality';
    final asked = _asked[key];
    final now = DateTime.now();
    if (asked != null && now.difference(asked) < _askAgainAfter) return;
    _asked[key] = now;
    unawaited(
      _client
          .post(Uri.parse('$_api/play/$youtubeId/prefetch?quality=$quality'))
          .timeout(const Duration(seconds: 15))
          .then((r) {
            if (r.statusCode != 202) {
              _asked.remove(key);
              logW('[Stream] prefetch $youtubeId: ${r.statusCode}');
            }
          })
          .catchError((Object e) {
            _asked.remove(key);
            logW('[Stream] prefetch $youtubeId failed: $e');
          }),
    );
  }

  /// Why [youtubeId] didn't play: whether the server answers and, if
  /// YouTube didn't give it the song, why.
  Future<({bool serverOn, YoutubeRefusal? why})> whyNot(
    String youtubeId,
  ) async {
    try {
      final r = await _client
          .get(Uri.parse('$_api/play/$youtubeId/why'))
          .timeout(const Duration(seconds: 5));
      return (
        serverOn: true,
        why: r.statusCode == 200
            ? YoutubeRefusal.byName((jsonDecode(r.body) as Map)['why'])
            : null, // a server from before this
      );
    } catch (e) {
      logW('[Stream] why $youtubeId failed: $e');
      return (serverOn: false, why: null);
    }
  }

  // ── Storage (Settings) ────────────────────────────────────────────────

  /// What the saved covers of streamed songs take, in bytes.
  Future<int> coversSize() async {
    try {
      var total = 0;
      await for (final e in (await _coversDir()).list()) {
        if (e is File) total += await e.length();
      }
      return total;
    } catch (e) {
      logW('[Stream] covers size: $e');
      return 0;
    }
  }

  /// Deletes the saved covers of streamed songs (the views show the
  /// placeholder until a song is streamed again).
  Future<void> clearCovers() async {
    try {
      await for (final e in (await _coversDir()).list()) {
        if (e is File) await e.delete();
      }
    } catch (e) {
      logW('[Stream] clearing covers: $e');
    }
  }

  /// What the server keeps for streaming: bytes used, its limit, and the
  /// least and most the limit may be. [clear] empties it first; [limitMb]
  /// sets the limit first. Null if it can't be asked.
  Future<ServerCache?> serverCache({bool clear = false, int? limitMb}) async {
    try {
      final uri = Uri.parse(
        '$_api/play/cache${limitMb == null ? '' : '?max_mb=$limitMb'}',
      );
      final r =
          await (clear
                  ? _client.delete(uri)
                  : limitMb != null
                  ? _client.put(uri)
                  : _client.get(uri))
              .timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(r.body) as Map;
      int n(String k, int fallback) => (j[k] as num?)?.toInt() ?? fallback;
      final max = n('max', 1 << 30);
      return (
        used: n('used', 0),
        max: max,
        min: n('min', max),
        top: n('top', max),
      );
    } catch (e) {
      logW('[Stream] server cache: $e');
      return null;
    }
  }

  /// Side of the covers asked for, as downloads get them (the API's
  /// ARTWORK_SIZE). Mobile data may ask for less some day.
  static const artworkSize = 1200;

  /// Saves the cover of [youtubeId] in its best quality (see
  /// [_coverCandidates]), or the search's small one when Settings saves
  /// data ([PlaybackSettings.smallArt]); its path, or null without one (the
  /// views show the note placeholder). [url] is the search's own image.
  Future<String?> _cover(
    String youtubeId,
    String? url, {
    bool askServer = true,
  }) async {
    try {
      final dir = await _coversDir();
      final small = _prefs?.smallArt ?? false;
      // ".hq": large covers (".sm": the search's small ones).
      final large = File(p.join(dir.path, '$youtubeId.hq.jpg'));
      final file = small ? File(p.join(dir.path, '$youtubeId.sm.jpg')) : large;
      for (final have in {large, file}) {
        if (await have.exists()) {
          await have.setLastModified(DateTime.now());
          return have.path;
        }
      }
      final candidates = small
          ? [
              if (url != null && url.isNotEmpty)
                url
              else if (!youtubeId.startsWith('lcl'))
                videoThumbnail(youtubeId, large: false),
            ]
          : await _coverCandidates(youtubeId, url, askServer: askServer);
      for (final candidate in candidates) {
        try {
          final resp = await _client
              .get(Uri.parse(candidate))
              .timeout(const Duration(seconds: 4));
          if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) continue;
          await file.writeAsBytes(resp.bodyBytes);
          unawaited(_trim(dir));
          return file.path;
        } catch (e) {
          logW('[Stream] cover $candidate skipped: $e');
        }
      }
      return null;
    } catch (e) {
      logW('[Stream] cover of $youtubeId skipped: $e');
      return null;
    }
  }

  /// [youtubeId]'s cover (a saved file, kept with the streamed songs'), or
  /// null: for songs continued from another device.
  Future<String?> coverOf(String youtubeId) => _cover(youtubeId, null);

  /// A song of the shared library that came from another device: its
  /// cover, saved for good (the streamed songs' covers are trimmed), or
  /// null without one.
  Future<String?> keptCoverFor(String youtubeId) async {
    final got = await _cover(youtubeId, null);
    if (got == null) return null;
    try {
      final dir = Directory(
        p.join((await _coversDir()).parent.path, 'library_covers'),
      );
      await dir.create(recursive: true);
      final kept = p.join(dir.path, '$youtubeId.jpg');
      await File(got).copy(kept);
      return kept;
    } catch (e) {
      logW('[Stream] keeping the cover of $youtubeId: $e');
      return null;
    }
  }

  /// Where to get [youtubeId]'s cover, best first: the square album cover
  /// the server finds if [askServer] (what downloads get; songs only, not
  /// music videos), then the search's image in its largest size, then as it came (search
  /// results and suggestions bring small ones, 120 px).
  Future<List<String>> _coverCandidates(
    String youtubeId,
    String? url, {
    required bool askServer,
  }) async {
    final out = <String>[];
    if (askServer) {
      try {
        final r = await _client
            .get(Uri.parse('$_api/artwork/$youtubeId'))
            .timeout(const Duration(seconds: 3));
        if (r.statusCode == 200) {
          final square = (jsonDecode(r.body) as Map)['thumbnail_url'];
          if (square is String && square.isNotEmpty) out.add(square);
        }
      } catch (e) {
        logW('[Stream] square cover of $youtubeId: $e');
      }
    }
    if (url != null && url.isNotEmpty) {
      final big = largestCover(url);
      if (big != url) out.add(big);
      out.add(url);
    } else if (!youtubeId.startsWith('lcl')) {
      // No image to go by (a song from another device, or continued from
      // one): a music video has no square cover, so its own thumbnail, as
      // its download got on the PC.
      out
        ..add(videoThumbnail(youtubeId))
        ..add(videoThumbnail(youtubeId, large: false));
    }
    return out;
  }

  /// A YouTube video's thumbnail: full resolution (missing on some videos:
  /// a 404), or 480×360, which every video has.
  static String videoThumbnail(String youtubeId, {bool large = true}) =>
      'https://i.ytimg.com/vi/$youtubeId/'
      '${large ? 'maxresdefault' : 'hqdefault'}.jpg';

  /// [url] in its largest size: YouTube Music covers ("=w120-h120") at
  /// [artworkSize], video thumbnails at their full resolution.
  static String largestCover(String url) {
    final size = RegExp(r'=w\d+-h\d+');
    if (size.hasMatch(url)) {
      return url.replaceFirst(size, '=w$artworkSize-h$artworkSize');
    }
    final video = RegExp(
      r'^(https://i\.ytimg\.com/vi/[^/]+/)[a-z]*default\.(jpg|webp)',
    ).firstMatch(url);
    if (video != null) return '${video.group(1)}maxresdefault.jpg';
    return url;
  }

  /// Keeps the newest [maxCovers] covers.
  Future<void> _trim(Directory dir) async {
    try {
      final files = await dir
          .list()
          .where((e) => e is File)
          .cast<File>()
          .toList();
      if (files.length <= maxCovers) return;
      final dated = [for (final f in files) (f, (await f.stat()).modified)]
        ..sort((a, b) => a.$2.compareTo(b.$2));
      for (final (f, _) in dated.take(files.length - maxCovers)) {
        await f.delete();
      }
    } catch (e) {
      logW('[Stream] trimming covers: $e');
    }
  }

  static Future<Directory> _defaultCoversDir() async {
    final base = await getApplicationCacheDirectory();
    return Directory(
      p.join(base.path, 'stream_covers'),
    ).create(recursive: true);
  }
}

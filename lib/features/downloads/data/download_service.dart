// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../../core/database/settings_service.dart';
import '../../../core/l10n/language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/youtube_refusal.dart';
import '../../player/data/lyrics_service.dart';
import '../../search/data/search_suggestions.dart';
import '../../search/models/search_result.dart';
import '../../../core/models/song.dart';
import '../../../core/utils/logging.dart';
import '../../../core/utils/same_file.dart';
import '../../../core/database/database.service.dart';
import 'storage_paths.dart';
import 'util.dart';

/// A song brought up again ([DownloadService.download] replacing) has no
/// better audio than the one saved (YouTube has no Opus for it).
/// The PC's server refused this device: it isn't paired (or not over
/// Tailscale). Its text is for the user.
class NotPairedException implements Exception {
  const NotPairedException();

  /// Whether a server answer means that.
  static bool refused(int status) => status == 401 || status == 403;

  @override
  String toString() => tr.notPaired;
}

class NoBetterAudioException implements Exception {
  final String youtubeId;

  NoBetterAudioException(this.youtubeId);

  @override
  String toString() => 'NoBetterAudioException: $youtubeId';
}

class DuplicateSongException implements Exception {
  final String youtubeId;

  DuplicateSongException(this.youtubeId);

  @override
  String toString() => 'DuplicateSongException: $youtubeId already exists';
}

/// The link isn't to a single video (a playlist, album, channel or another
/// site). Only single songs can be downloaded for now.
class UnsupportedLinkException implements Exception {
  final String url;

  UnsupportedLinkException(this.url);

  @override
  String toString() => 'UnsupportedLinkException: $url';
}

/// The download was cancelled ([DownloadCancel.cancel]).
class DownloadCancelledException implements Exception {
  @override
  String toString() => 'DownloadCancelledException';
}

/// Lets the caller cancel a download in progress: the API stops it and
/// drops its files, and [DownloadService.download] throws
/// [DownloadCancelledException].
class DownloadCancel {
  bool _cancelled = false;
  Future<void> Function()? _onCancel;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _onCancel?.call();
  }

  /// What cancelling does once the API has a job for the download.
  void _attach(Future<void> Function() onCancel) {
    _onCancel = onCancel;
    if (_cancelled) onCancel();
  }
}

class DownloadService {
  final DatabaseService _db;
  final http.Client _client;
  final SettingsService? _settings;

  DownloadService({
    DatabaseService? database,
    http.Client? httpClient,
    SettingsService? settings,
  }) : _db = database ?? DatabaseService(),
       _client = httpClient ?? ApiClient(settings),
       _settings = settings;

  String get _apiUrl => _settings?.apiUrl ?? AppConfig.apiUrl;

  void init() {}

  Future<bool> checkHealth() async {
    try {
      final resp = await _client
          .get(Uri.parse('$_apiUrl/health'))
          .timeout(const Duration(seconds: 5));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<List<SearchResult>> searchYoutube(String query) async {
    final uri = Uri.parse(
      _apiUrl,
    ).replace(path: '/search', queryParameters: {'q': query, 'limit': '10'});
    final resp = await _client.get(uri).timeout(const Duration(seconds: 20));
    if (NotPairedException.refused(resp.statusCode)) {
      throw const NotPairedException();
    }
    if (resp.statusCode != 200) {
      throw Exception('Search failed: ${resp.statusCode}');
    }
    // Decode as UTF-8: the API sends JSON without a charset and `resp.body`
    // would fall back to Latin-1 (accents like "Zoé" came out garbled).
    final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List<dynamic>;
    return list
        .cast<Map<String, dynamic>>()
        .map(SearchResult.fromJson)
        .toList();
  }

  /// YouTube Music's lyrics of a song ([videoId]), timed and plain: both
  /// null if it has none. Null if it couldn't be asked. Never throws.
  Future<FoundLyrics?> lyricsOf(String videoId) async {
    try {
      final uri = Uri.parse(_apiUrl).replace(path: '/lyrics/$videoId');
      final resp = await _client.get(uri).timeout(const Duration(seconds: 15));
      if (resp.statusCode == 404) return (synced: null, plain: null);
      if (resp.statusCode != 200) return null;
      final json =
          jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      String? text(String key) => switch (json[key]) {
        final String s when s.trim().isNotEmpty => s,
        _ => null,
      };
      return (synced: text('synced'), plain: text('plain'));
    } catch (e) {
      logW('[DownloadService] lyrics of $videoId: $e');
      return null;
    }
  }

  /// [lines] of lyrics translated to [to] by the server: one for each, empty
  /// where there's nothing to add; no lines if they're in that language
  /// already. Null if it can't be done now. Never throws.
  Future<LyricsTranslation?> translateLyrics(
    List<String> lines,
    String to,
  ) async {
    try {
      final resp = await _client
          .post(
            Uri.parse(_apiUrl).replace(path: '/translate'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'lines': lines, 'to': to}),
          )
          .timeout(const Duration(seconds: 30));
      if (resp.statusCode != 200) return null;
      return LyricsTranslation.fromJson(
        jsonDecode(utf8.decode(resp.bodyBytes)),
      );
    } catch (e) {
      logW('[DownloadService] translating lyrics: $e');
      return null;
    }
  }

  /// The song a pasted link points to ([videoId]), as a search result:
  /// title, author, length and cover. Null if YouTube doesn't have it or
  /// it can't play; throws if the server can't be asked.
  Future<SearchResult?> songOfLink(String videoId) async {
    final uri = Uri.parse(_apiUrl).replace(path: '/song/$videoId');
    final resp = await _client.get(uri).timeout(const Duration(seconds: 20));
    if (NotPairedException.refused(resp.statusCode)) {
      throw const NotPairedException();
    }
    if (resp.statusCode == 404 || resp.statusCode == 400) return null;
    if (resp.statusCode != 200) {
      throw Exception('Search failed: ${resp.statusCode}');
    }
    return SearchResult.fromJson(
      jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>,
    );
  }

  /// The album or playlist a pasted link points to ([listId], see
  /// youtubeListId): its name and songs. Null if YouTube doesn't have it
  /// (or it's private); throws if the server can't be asked.
  Future<LinkCollection?> collectionOfLink(String listId) async {
    final uri = Uri.parse(_apiUrl).replace(path: '/collection/$listId');
    final resp = await _client.get(uri).timeout(const Duration(seconds: 30));
    if (NotPairedException.refused(resp.statusCode)) {
      throw const NotPairedException();
    }
    if (resp.statusCode == 404 || resp.statusCode == 400) return null;
    if (resp.statusCode != 200) {
      throw Exception('Search failed: ${resp.statusCode}');
    }
    return LinkCollection.fromJson(
      jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>,
    );
  }

  /// YouTube Music suggestions for a partial query. Never throws: on any
  /// failure (API down, timeout) returns an empty list.
  /// Completions of [query] and the songs YouTube Music suggests for it
  /// (none from an older API that only has /suggest). Never throws.
  Future<SuggestionsAnswer> suggestions(String query) async {
    final q = query.trim();
    const none = (texts: <String>[], songs: <SearchResult>[]);
    if (q.isEmpty) return none;
    try {
      final uri = Uri.parse(
        _apiUrl,
      ).replace(path: '/suggestions', queryParameters: {'q': q});
      final resp = await _client.get(uri).timeout(const Duration(seconds: 5));
      if (resp.statusCode == 404) {
        return (texts: await suggest(q), songs: const <SearchResult>[]);
      }
      if (resp.statusCode != 200) return none;
      final json =
          jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      return (
        texts: (json['texts'] as List<dynamic>? ?? [])
            .whereType<String>()
            .toList(),
        songs: (json['songs'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(SearchResult.fromJson)
            .where((s) => s.youtubeId.isNotEmpty)
            .toList(),
      );
    } catch (_) {
      return none;
    }
  }

  Future<List<String>> suggest(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    try {
      final uri = Uri.parse(
        _apiUrl,
      ).replace(path: '/suggest', queryParameters: {'q': q});
      final resp = await _client.get(uri).timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return const [];
      final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List<dynamic>;
      return list.whereType<String>().toList();
    } catch (_) {
      return const [];
    }
  }

  /// Downloads the song at [url] (a link to a single YouTube / YouTube
  /// Music video) through the API, saves it with its artwork and adds it to
  /// the database.
  ///
  /// Throws [UnsupportedLinkException] for other links,
  /// [YoutubeRefusedException] if YouTube doesn't give the song,
  /// [DuplicateSongException] if the library already has it (checked before
  /// asking the API), and [DownloadCancelledException] if [cancel] is used.
  /// [onProgress] gets 0–1 while the server downloads, then while the file
  /// comes over.
  ///
  /// [quality] is YouTube's Opus stream to keep: "high", "normal" or
  /// "low" (saved as `<id>.opus`, `<id>.normal.opus`, `<id>.low.opus`).
  ///
  /// [replacing] saves a song of the library again in [quality]: it's
  /// downloaded again but only its file is saved (as Opus;
  /// [NoBetterAudioException] if YouTube has none), not its artwork nor a
  /// database row. The caller points the song at it.
  Future<Song> download(
    String url, {
    void Function(double progress)? onProgress,
    DownloadCancel? cancel,
    bool replacing = false,
    String quality = 'high',
  }) async {
    final normalizedUrl = normalizeWatchUrl(url);
    final videoId = youtubeVideoId(url);
    if (normalizedUrl == null || videoId == null) {
      throw UnsupportedLinkException(url);
    }
    if (!replacing && await _db.existsByYoutubeId(videoId)) {
      throw DuplicateSongException(videoId);
    }
    void checkCancelled() {
      if (cancel?.isCancelled ?? false) throw DownloadCancelledException();
    }

    checkCancelled();

    // 1. POST /download → { job_id } (responds in ~100ms)
    logI('[DownloadService] start: $normalizedUrl');
    final postResp = await _client
        .post(
          Uri.parse('$_apiUrl/download'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'url': normalizedUrl, 'quality': quality}),
        )
        .timeout(const Duration(seconds: 30));

    if (NotPairedException.refused(postResp.statusCode)) {
      throw const NotPairedException();
    }
    if (postResp.statusCode != 200) {
      throw Exception('API error ${postResp.statusCode}: ${postResp.body}');
    }

    final jobId =
        (jsonDecode(postResp.body) as Map<String, dynamic>)['job_id'] as String;
    logI('[DownloadService] job_id: $jobId');
    cancel?._attach(() async {
      try {
        await _client
            .delete(Uri.parse('$_apiUrl/download/$jobId'))
            .timeout(const Duration(seconds: 10));
      } catch (e) {
        logW('[DownloadService] cancel failed: $e');
      }
    });

    // 2. GET /progress/{job_id} — SSE stream with real yt-dlp progress
    Map<String, dynamic>? meta;
    final sseResp = await _client
        .send(http.Request('GET', Uri.parse('$_apiUrl/progress/$jobId')))
        .timeout(const Duration(seconds: 15));

    await for (final event in _parseSse(
      sseResp.stream.timeout(const Duration(minutes: 10)),
    )) {
      final stage = event['stage'] as String? ?? '';
      final percent = (event['percent'] as num?)?.toDouble() ?? 0.0;
      if (stage == 'cancelled') throw DownloadCancelledException();
      checkCancelled();
      onProgress?.call(percent / 100.0);

      if (stage == 'complete') {
        meta = event['meta'] as Map<String, dynamic>?;
        break;
      }
      if (stage == 'error') {
        logW('[DownloadService] $videoId: ${event['message']}');
        throw YoutubeRefusedException(
          YoutubeRefusal.byName(event['why']) ?? YoutubeRefusal.other,
        );
      }
    }
    checkCancelled();

    // Extract metadata from the SSE complete event
    final youtubeId = meta?['youtube_id'] as String? ?? '';
    final title = meta?['title'] as String? ?? 'Unknown';
    final author = meta?['author'] as String? ?? 'Unknown';
    final thumbnailCdnUrl = meta?['thumbnail_url'] as String?;

    // Another download of the same song may have finished meanwhile.
    if (!replacing &&
        youtubeId.isNotEmpty &&
        await _db.existsByYoutubeId(youtubeId)) {
      cancel?.cancel(); // frees the server's copy
      throw DuplicateSongException(youtubeId);
    }

    // 3. GET /stream/{job_id} — receive the audio, as YouTube sent it
    final dir = await StoragePaths.appDownloadsDir();

    final streamResp = await _client
        .send(http.Request('GET', Uri.parse('$_apiUrl/stream/$jobId')))
        .timeout(const Duration(seconds: 30));

    if (streamResp.statusCode == 410) throw DownloadCancelledException();
    if (streamResp.statusCode != 200) {
      throw Exception('Stream error ${streamResp.statusCode}');
    }
    final ext = audioExtensionOf(streamResp.headers['content-disposition']);
    if (replacing && ext != 'opus') {
      // Nothing better: the saved file stays.
      unawaited(
        _client
            .delete(Uri.parse('$_apiUrl/download/$jobId'))
            .then((_) {}, onError: (_) {}),
      );
      throw NoBetterAudioException(youtubeId);
    }
    final audioName = ext == 'opus' && quality != 'high'
        ? '$youtubeId.$quality.opus'
        : '$youtubeId.$ext';
    final audioPath = StoragePaths.join(dir.path, audioName);

    final contentLength =
        int.tryParse(streamResp.headers['content-length'] ?? '') ?? 0;
    int received = 0;

    final file = File(audioPath);
    final sink = file.openWrite();
    var complete = false;
    try {
      await for (final chunk in streamResp.stream.timeout(
        const Duration(minutes: 10),
      )) {
        checkCancelled();
        sink.add(chunk);
        received += chunk.length;
        if (contentLength > 0) onProgress?.call(received / contentLength);
      }
      await sink.flush();
      complete = true;
    } finally {
      await sink.close();
      // A cut transfer leaves no half file behind.
      if (!complete && await file.exists()) await file.delete();
    }
    logI('[Downloader] $audioName complete (${received ~/ 1024} KB)');

    if (replacing) {
      onProgress?.call(1);
      return Song(
        youtubeId: youtubeId,
        title: title,
        author: author,
        filePath: audioPath,
      );
    }

    // Download thumbnail locally (best-effort)
    String? artPath;
    if (thumbnailCdnUrl != null && thumbnailCdnUrl.isNotEmpty) {
      try {
        final thumbPath = StoragePaths.join(dir.path, '$youtubeId.jpg');
        final thumbResp = await _client
            .get(Uri.parse(thumbnailCdnUrl))
            .timeout(const Duration(seconds: 15));
        if (thumbResp.statusCode == 200) {
          await File(thumbPath).writeAsBytes(thumbResp.bodyBytes);
          artPath = thumbPath;
        }
      } catch (e) {
        logI('[Thumb] skipped: $e');
      }
    }

    final song = Song(
      youtubeId: youtubeId,
      title: title,
      author: author,
      filePath: audioPath,
      thumbnailUrl: artPath,
      duration: (meta?['duration'] as num?)?.toInt() ?? 0,
    );

    // With its id: without it the song can't go in a playlist.
    final id = await _db.upsertSong(song);
    onProgress?.call(1);
    return song.copyWith(id: id);
  }

  /// Parses a Server-Sent Events byte stream into a stream of JSON objects.
  /// SSE format: lines prefixed with "data: ", events separated by blank lines.
  Stream<Map<String, dynamic>> _parseSse(Stream<List<int>> bytes) async* {
    final lines = bytes.transform(utf8.decoder).transform(const LineSplitter());

    await for (final line in lines) {
      if (line.startsWith('data: ')) {
        final payload = line.substring(6).trim();
        if (payload.isEmpty) continue;
        try {
          yield jsonDecode(payload) as Map<String, dynamic>;
        } catch (_) {}
      }
    }
  }

  /// The extension to save a download with, from the server's file name:
  /// "opus" (YouTube's original audio) or "m4a" (when a song has no Opus,
  /// and from servers before Opus downloads).
  static String audioExtensionOf(String? contentDisposition) {
    final name = RegExp(
      r'filename="?([^";]+)"?',
    ).firstMatch(contentDisposition ?? '')?.group(1);
    final ext = name == null ? '' : p.extension(name).toLowerCase();
    const known = {'.opus', '.ogg', '.m4a', '.mp3', '.webm'};
    return known.contains(ext) ? ext.substring(1) : 'm4a';
  }

  /// Opens the file picker and returns the chosen file's path and a suggested
  /// title (filename without extension). Returns null if the user cancelled.
  Future<({String srcPath, String suggestedTitle})?> pickLocalFile() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'm4a', 'aac', 'flac', 'ogg', 'opus', 'wav'],
    );
    final srcPath = file?.path;
    if (srcPath == null) return null;
    return (
      srcPath: srcPath,
      suggestedTitle: p.basenameWithoutExtension(srcPath),
    );
  }

  /// Copies [srcPath] to the downloads dir, inserts it into the library with
  /// [title] and [author], and returns the new [Song]. The copy is named
  /// after the song's own id: with the name it came with, a download could
  /// be saved over it. Throws [DuplicateSongException] if a song already has
  /// the same audio.
  Future<Song> saveLocalFile(
    String srcPath,
    String title,
    String author,
  ) async {
    final dir = await StoragePaths.appDownloadsDir();
    final source = File(srcPath);
    for (final s in await _db.getAllSongs()) {
      if (s.isStream) continue;
      final saved = File(s.filePath);
      if (await saved.exists() && await sameFile(source, saved)) {
        throw DuplicateSongException(s.youtubeId);
      }
    }

    final youtubeId =
        'lcl${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    final destPath = p.join(dir.path, '$youtubeId${p.extension(srcPath)}');
    await source.copy(destPath);
    final song = Song(
      youtubeId: youtubeId,
      title: title,
      author: author.isEmpty ? 'Unknown' : author,
      filePath: destPath,
      thumbnailUrl: null,
      duration: 0,
    );

    final id = await _db.insertSong(song);
    logI('[Import] Added local file: $title');
    return song.copyWith(id: id);
  }

  Future<void> dispose() async {
    _client.close();
  }
}

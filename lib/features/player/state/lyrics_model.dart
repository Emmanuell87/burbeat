// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/features/player/data/lyrics_service.dart';

export 'package:burbeat/features/player/data/lyrics_service.dart'
    show LyricLine, LyricsTranslation;

enum LyricsStatus { idle, loading, found, notFound, error }

/// How the translation of the lyrics showing stands. [none]: not asked for.
enum TranslationStatus { none, loading, shown, sameLanguage, failed }

/// The lyrics of the song playing, and the line being sung.
///
/// Where they come from, in order: YouTube Music's timed lyrics (through the
/// server, by the song's own id), LRCLIB's timed ones (asked straight from
/// this device), and if neither is timed, the plain text (LRCLIB's from the
/// same answer, else YouTube Music's). Anyone writes LRCLIB's times: of 11
/// songs whose lines were compared with the voice in the audio, four were
/// off by 0.3 to 2.4 seconds, and YouTube Music's weren't.
/// LRCLIB is asked with the song's length, so it never answers another
/// version of it.
///
/// What's found is kept in the library and shown at once the next time;
/// plain lyrics, and LRCLIB's from when YouTube Music couldn't be asked, are
/// looked up again meanwhile.
///
/// With [translating] on, each song's lines are also shown translated: an
/// automatic translation, made by the server and kept with the lyrics.
class LyricsModel extends ChangeNotifier {
  final LyricsService _service;
  final PlayerStateModel _player;
  final DatabaseService _db = DatabaseService();

  /// YouTube Music's lyrics of a song (null: it couldn't be asked).
  final Future<FoundLyrics?> Function(String youtubeId)? _second;

  /// Translates lines to a language (null: it can't be done now).
  final Future<LyricsTranslation?> Function(List<String> lines, String to)?
  _translator;

  /// Written before the timed lyrics kept, once YouTube Music answered: which
  /// ones they are. Without either, it's still to be asked.
  static const _fromYtm = '[from:ytm]\n';
  static const _fromLrclib = '[from:lrclib]\n';

  /// How long LRCLIB's lyrics wait for YouTube Music's.
  static const _secondWait = Duration(seconds: 4);

  /// Remembers [translating].
  final SettingsService? _settings;

  /// The language translations are in.
  static const translateTo = 'es';

  LyricsStatus status = LyricsStatus.idle;
  List<LyricLine> lines = [];
  int currentIndex = -1;

  /// Whether [lines] are timed. Plain ones have no line being sung.
  bool synced = true;

  /// Whether the lyrics show their translation; it stays on for the next
  /// songs.
  bool get translating => _translating;
  late bool _translating = _settings?.translateLyrics ?? false;

  /// [lines] translated, one for each (empty: nothing to add); null when
  /// there's none to show.
  List<String>? translation;
  TranslationStatus translationStatus = TranslationStatus.none;

  String? _lastTrackId;
  bool _disposed = false;

  LyricsModel(
    this._service,
    this._player, {
    Future<FoundLyrics?> Function(String youtubeId)? second,
    Future<LyricsTranslation?> Function(List<String> lines, String to)?
    translator,
    SettingsService? settings,
  }) : _second = second,
       _translator = translator,
       _settings = settings {
    _player.addListener(_onPlayerChanged);
    // Trigger once in case a track is already playing
    final id = _player.id;
    if (id != null) {
      _lastTrackId = id;
      _load(id, _player.author ?? '', _player.title ?? '');
    }
  }

  void _onPlayerChanged() {
    final id = _player.id;

    if (id != _lastTrackId) {
      _lastTrackId = id;
      if (id != null) {
        _load(id, _player.author ?? '', _player.title ?? '');
      } else {
        _clear();
      }
    } else {
      _syncPosition(_player.position);
    }
  }

  Future<void> _load(String youtubeId, String artist, String title) async {
    status = LyricsStatus.loading;
    lines = [];
    _dropTranslation();
    synced = true;
    currentIndex = -1;
    _lastPos = null; // a new track starting is not a seek
    if (!_disposed) notifyListeners();

    // 1. Load song from DB to get correct duration + check lyrics cache
    final results = await Future.wait([
      _db.getByYoutubeId(youtubeId),
      _db.getSyncedLyrics(youtubeId),
    ]);
    if (_disposed || _lastTrackId != youtubeId) return;

    final song = results[0] as Song?;
    final cached = results[1] as String?;

    final keptPlain = cached != null && cached.trim().isNotEmpty
        ? !LyricsService.isTimed(cached)
        : null;
    if (cached != null && keptPlain != null) {
      _show(cached);
      notifyListeners();
      unawaited(_translate());
      if (!keptPlain) {
        await _improve(youtubeId, cached, song, artist, title);
        return;
      }
      // Plain: a timed version may have turned up since.
    }

    // 2. Look them up.
    final q = await _lookupFor(youtubeId, song, artist, title);
    if (q == null) return;
    _logLookup('fetching', q);
    final found = await _find(youtubeId, q);
    if (_disposed || _lastTrackId != youtubeId) return;
    if (keptPlain == true) {
      // Only a timed version replaces the plain one kept.
      if (found == null || !LyricsService.isTimed(found)) return;
    }
    if (found == null) {
      print('[Lyrics] not found');
      status = LyricsStatus.notFound;
    } else {
      _show(found);
      print('[Lyrics] found ${lines.length} lines (synced: $synced)');
      _db.saveSyncedLyrics(youtubeId, found);
    }
    notifyListeners();
    unawaited(_translate());
  }

  /// The timed lyrics [kept] and showing are LRCLIB's: YouTube Music's take
  /// their place, if it has them.
  Future<void> _improve(
    String youtubeId,
    String kept,
    Song? song,
    String artist,
    String title,
  ) async {
    if (kept.startsWith(_fromYtm) ||
        kept.startsWith(_fromLrclib) ||
        _second == null ||
        !_isVideoId(youtubeId)) {
      return;
    }
    final q = await _lookupFor(youtubeId, song, artist, title);
    if (q == null) return;
    final ytm = await _askSecond(youtubeId);
    if (ytm == null || _disposed || _lastTrackId != youtubeId) return;
    final better = _timed(ytm, q.duration);
    if (better == null) {
      unawaited(
        _db.saveSyncedLyrics(
          youtubeId,
          '$_fromLrclib$kept',
          keepTranslation: true,
        ),
      );
      return;
    }
    print('[Lyrics] YouTube Music\'s times replace the ones kept');
    final before = [for (final l in lines) l.text];
    _show(better);
    // The same lines at other times: their translation is still good.
    final sameText = listEquals(before, [for (final l in lines) l.text]);
    await _db.saveSyncedLyrics(
      youtubeId,
      '$_fromYtm$better',
      keepTranslation: sameText,
    );
    if (_disposed || _lastTrackId != youtubeId) return;
    notifyListeners();
    unawaited(_translate());
  }

  /// YouTube Music's answer; null if there wasn't one.
  Future<FoundLyrics?> _askSecond(String youtubeId) async {
    try {
      return await _second?.call(youtubeId);
    } catch (_) {
      return null;
    }
  }

  /// The timed lyrics in [found]; null if there are none, or they go on after
  /// the song is over (another version's).
  String? _timed(FoundLyrics? found, Duration? length) {
    final text = found?.synced;
    if (text == null || !LyricsService.isTimed(text)) return null;
    final parsed = _service.parseLrc(text);
    if (parsed.isEmpty) return null;
    if (length != null &&
        parsed.last.time > length + const Duration(seconds: 1)) {
      return null;
    }
    return text;
  }

  /// Shows or hides the translation, from now on. Returns how it went for
  /// the lyrics showing.
  Future<TranslationStatus> setTranslating(bool on) async {
    _translating = on;
    unawaited(_settings?.setTranslateLyrics(on));
    if (!on) {
      _dropTranslation();
      notifyListeners();
      return translationStatus;
    }
    await _translate();
    return translationStatus;
  }

  void _dropTranslation() {
    translation = null;
    translationStatus = TranslationStatus.none;
  }

  /// Gets the translation of [lines]: the one kept, or a new one.
  Future<void> _translate() async {
    final id = _lastTrackId;
    final of = lines;
    if (!_translating || id == null || of.isEmpty || _disposed) return;
    // The lyrics changed, or it was turned off, meanwhile.
    bool stale() => _disposed || !_translating || !identical(lines, of);

    translationStatus = TranslationStatus.loading;
    notifyListeners();
    var found = await _keptTranslation(id, of.length);
    if (stale()) return;
    if (found == null) {
      found = await _translator?.call([
        for (final l in of) l.text,
      ], translateTo);
      if (found?.lines case final l? when l.length != of.length) found = null;
      if (stale()) return;
      if (found != null) {
        unawaited(
          _db.saveLyricsTranslation(
            id,
            jsonEncode({'to': translateTo, ...found.toJson()}),
          ),
        );
      }
    }
    translation = found?.lines;
    translationStatus = switch (found) {
      null => TranslationStatus.failed,
      LyricsTranslation(lines: null) => TranslationStatus.sameLanguage,
      _ => TranslationStatus.shown,
    };
    notifyListeners();
  }

  /// The translation kept in the library, if it fits lyrics of [length]
  /// lines.
  Future<LyricsTranslation?> _keptTranslation(String id, int length) async {
    try {
      final text = await _db.getLyricsTranslation(id);
      if (text == null) return null;
      final json = jsonDecode(text) as Map<String, dynamic>;
      if (json['to'] != translateTo) return null;
      final kept = LyricsTranslation.fromJson(json);
      return (kept.lines?.length ?? length) == length ? kept : null;
    } catch (_) {
      return null; // unreadable: asked again
    }
  }

  /// Shows [text]: timed (LRC) or plain.
  void _show(String text) {
    synced = LyricsService.isTimed(text);
    lines = synced ? _service.parseLrc(text) : _service.parsePlain(text);
    _dropTranslation();
    currentIndex = -1;
    status = lines.isEmpty ? LyricsStatus.notFound : LyricsStatus.found;
    if (synced && lines.isNotEmpty) _syncPosition(_player.position);
  }

  /// The best lyrics for the song (see the class): LRC or plain text.
  Future<String?> _find(
    String youtubeId,
    ({String artist, String title, Duration? duration}) q,
  ) async {
    // Both at once: LRCLIB's answer is ready if YouTube Music's isn't timed.
    final first = _service.fetch(q.artist, q.title, duration: q.duration);
    final second = _isVideoId(youtubeId)
        ? _askSecond(youtubeId)
        : Future<FoundLyrics?>.value();
    var ytm = await second.timeout(_secondWait, onTimeout: () => null);
    if (_timed(ytm, q.duration) case final s?) {
      print('[Lyrics] timed lyrics from YouTube Music');
      return '$_fromYtm$s';
    }
    final lrclib = await first;
    if (lrclib?.synced case final s? when LyricsService.isTimed(s)) {
      // Late or without an answer, it's asked again the next time.
      return ytm == null ? s : '$_fromLrclib$s';
    }
    // Nothing else to show: it's worth the wait.
    ytm ??= await second;
    if (_timed(ytm, q.duration) case final s?) return '$_fromYtm$s';
    return lrclib?.plain ?? ytm?.plain;
  }

  static final _videoId = RegExp(r'^[A-Za-z0-9_-]{11}$');

  /// Songs from YouTube (imported files have other ids).
  static bool _isVideoId(String id) => _videoId.hasMatch(id);

  /// Search parameters for [youtubeId]. Null if the track changed meanwhile.
  Future<({String artist, String title, Duration? duration})?> _lookupFor(
    String youtubeId,
    Song? song,
    String artist,
    String title,
  ) async {
    // Prefer DB values — player fields can lag one track behind on fast changes.
    final searchArtist = (song?.author.isNotEmpty == true)
        ? song!.author
        : artist;
    final searchTitle = (song?.title.isNotEmpty == true) ? song!.title : title;

    // The length decoded from the file being played is authoritative; the
    // stored value is only a fallback if the player can't report it in time.
    final decoded = await _player.decodedDurationOf(youtubeId);
    if (_disposed || _lastTrackId != youtubeId) return null;
    final duration =
        decoded ??
        ((song != null && song.duration > 0)
            ? Duration(seconds: song.duration)
            : null);
    return (artist: searchArtist, title: searchTitle, duration: duration);
  }

  void _logLookup(
    String label,
    ({String artist, String title, Duration? duration}) q,
  ) {
    print(
      '[Lyrics] $label — artist="${q.artist}" title="${q.title}" '
      'duration=${q.duration?.inSeconds ?? "none"}s',
    );
    print(
      '[Lyrics] url: ${_service.buildUri(q.artist, q.title, duration: q.duration)}',
    );
  }

  /// Increments every time playback jumps (a seek from the slider, keyboard,
  /// media keys or a lyric tap). The view uses it to bring the active line
  /// into view even when it is off-screen, which normal playback never does.
  int seekCount = 0;
  Duration? _lastPos;

  /// Normal playback moves forward in small steps; anything beyond these is
  /// a jump.
  static const _forwardJump = Duration(seconds: 2);
  static const _backwardJump = Duration(milliseconds: 500);

  void _syncPosition(Duration pos) {
    final last = _lastPos;
    _lastPos = pos;
    final jumped =
        last != null &&
        (pos - last > _forwardJump || last - pos > _backwardJump);
    if (jumped) seekCount++;

    // Plain lyrics: no line is being sung.
    if (lines.isEmpty || !synced) return;

    int idx = -1;
    for (int i = 0; i < lines.length; i++) {
      if (lines[i].time <= pos) {
        idx = i;
      } else {
        break;
      }
    }

    if (idx != currentIndex || jumped) {
      currentIndex = idx;
      notifyListeners();
    }
  }

  void _clear() {
    status = LyricsStatus.idle;
    lines = [];
    _dropTranslation();
    synced = true;
    currentIndex = -1;
    _lastPos = null;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _player.removeListener(_onPlayerChanged);
    super.dispose();
  }
}

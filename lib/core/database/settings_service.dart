// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../config/app_config.dart';
import '../platform/local_server.dart';
import '../utils/logging.dart';
import 'database.service.dart';

/// Persistent key-value settings, stored in the app's SQLite database.
///
/// SQLite survives a power cut in the middle of a write; the old
/// SharedPreferences file on Windows didn't (it's rewritten in place, and a
/// forced shutdown left it full of zeros, so the app couldn't start).
///
/// Every value is kept in memory, so getters are synchronous; setters update
/// it and then write the row. Values are stored as JSON.
///
/// Usage:
///   final settings = await SettingsService.load();
///   settings.volume                 // read
///   await settings.setVolume(0.7)   // write
///
/// Add new settings as typed getters/setters alongside [volume].
class SettingsService {
  SettingsService._(this._values, this._db);

  /// Settings that live only in memory (tests).
  @visibleForTesting
  SettingsService.inMemory([Map<String, Object> initial = const {}])
    : this._({...initial}, null);

  static const _table = 'settings';

  /// Set once the old SharedPreferences values were copied over (or found
  /// unreadable), so that's never tried again.
  static const _kImportedPrefs = 'meta.importedSharedPreferences';

  final Map<String, Object> _values;
  final DatabaseExecutor? _db;

  /// Opens the settings in the app database (importing the old
  /// SharedPreferences values the first time).
  static Future<SettingsService> load() async =>
      open(await DatabaseService().database, legacy: _readSharedPreferences);

  /// The settings stored in [db]. [legacy] supplies values to import once,
  /// on the first open; null from it means there was nothing to import.
  @visibleForTesting
  static Future<SettingsService> open(
    Database db, {
    Future<Map<String, Object>?> Function()? legacy,
  }) async {
    await createSchema(db);
    final values = <String, Object>{};
    for (final row in await db.query(_table)) {
      final key = row['key'] as String;
      try {
        final value = jsonDecode(row['value'] as String);
        if (value != null) values[key] = value as Object;
      } on FormatException {
        logW('[Settings] dropping unreadable value of $key');
      }
    }
    final settings = SettingsService._(values, db);
    if (!values.containsKey(_kImportedPrefs) && legacy != null) {
      await settings._import(await legacy() ?? const {});
    }
    await settings._moveToNewPort();
    return settings;
  }

  /// Creates the table (part of the app database's schema).
  static Future<void> createSchema(DatabaseExecutor db) => db.execute(
    'CREATE TABLE IF NOT EXISTS $_table ('
    'key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  );

  /// Copies [old] over without replacing values already set here.
  Future<void> _import(Map<String, Object> old) async {
    final fresh = {
      for (final e in old.entries)
        if (!_values.containsKey(e.key)) e.key: e.value,
    };
    _values.addAll(fresh);
    _values[_kImportedPrefs] = true;
    final db = _db;
    if (db == null) return;
    final batch = db.batch();
    for (final e in {...fresh, _kImportedPrefs: true}.entries) {
      batch.insert(_table, {
        'key': e.key,
        'value': jsonEncode(e.value),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
    if (fresh.isNotEmpty) {
      logI(
        '[Settings] imported ${fresh.length} value(s) from SharedPreferences',
      );
    }
  }

  /// The old SharedPreferences values, or null if there are none or the file
  /// can't be read (e.g. corrupted by a forced shutdown).
  static Future<Map<String, Object>?> _readSharedPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return {
        for (final key in prefs.getKeys())
          if (prefs.get(key) case final Object value) key: value,
      };
    } catch (e) {
      logW('[Settings] old SharedPreferences unreadable, starting fresh: $e');
      return null;
    }
  }

  // ── Storage ─────────────────────────────────────────────────────────────

  double? _double(String key) => switch (_values[key]) {
    final num v => v.toDouble(),
    _ => null,
  };

  int? _int(String key) => switch (_values[key]) {
    final int v => v,
    final num v => v.round(),
    _ => null,
  };

  bool? _bool(String key) => switch (_values[key]) {
    final bool v => v,
    _ => null,
  };

  String? _string(String key) => switch (_values[key]) {
    final String v => v,
    _ => null,
  };

  List<String>? _stringList(String key) => switch (_values[key]) {
    final List<Object?> v => v.whereType<String>().toList(),
    _ => null,
  };

  List<double>? _doubles(String key) => switch (_values[key]) {
    final List<Object?> v => [for (final n in v.whereType<num>()) n.toDouble()],
    _ => null,
  };

  /// Sets (or, with null, removes) [key]. Skips the write when nothing
  /// changed (the position is saved every few seconds, even when paused).
  Future<void> _put(String key, Object? value) async {
    final encoded = value == null ? null : jsonEncode(value);
    final old = _values[key];
    if ((old == null ? null : jsonEncode(old)) == encoded) return;
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
    final db = _db;
    if (db == null) return;
    try {
      if (encoded == null) {
        await db.delete(_table, where: 'key = ?', whereArgs: [key]);
      } else {
        await db.insert(_table, {
          'key': key,
          'value': encoded,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    } catch (e) {
      logW('[Settings] could not save $key: $e');
    }
  }

  // ── Playback and quality (Settings) ──────────────────────────────────────
  // Read through PlaybackSettings, which tells the views when they change.

  static const _kRadioAfterSearch = 'playback.radioAfterSearch';
  static const _kKeepPlaying = 'playback.keepPlaying';
  static const _kNormalizeVolume = 'playback.normalizeVolume';
  static const _kSkipSilence = 'playback.skipSilence';
  static const _kLoudness = 'playback.loudness';
  static const _kStreamQualityWifi = 'quality.streamWifi';
  static const _kStreamQualityMobile = 'quality.streamMobile';
  static const _kSmallArtOnMobile = 'quality.smallArtOnMobile';
  static const _kDownloadQuality = 'quality.download';
  static const _kStreamOnMobile = 'mobileData.stream';
  static const _kDownloadOnMobile = 'mobileData.download';

  bool? get radioAfterSearch => _bool(_kRadioAfterSearch);
  bool? get keepPlaying => _bool(_kKeepPlaying);
  bool? get normalizeVolume => _bool(_kNormalizeVolume);
  bool? get skipSilence => _bool(_kSkipSilence);
  String? get loudness => _string(_kLoudness);
  String? get streamQualityWifi => _string(_kStreamQualityWifi);
  String? get streamQualityMobile => _string(_kStreamQualityMobile);
  bool? get smallArtOnMobile => _bool(_kSmallArtOnMobile);
  String? get downloadQuality => _string(_kDownloadQuality);
  bool? get streamOnMobile => _bool(_kStreamOnMobile);
  bool? get downloadOnMobile => _bool(_kDownloadOnMobile);

  Future<void> setRadioAfterSearch(bool on) => _put(_kRadioAfterSearch, on);
  Future<void> setKeepPlaying(bool on) => _put(_kKeepPlaying, on);
  Future<void> setNormalizeVolume(bool on) => _put(_kNormalizeVolume, on);
  Future<void> setSkipSilence(bool on) => _put(_kSkipSilence, on);
  Future<void> setLoudness(String level) => _put(_kLoudness, level);
  Future<void> setStreamQualityWifi(String q) => _put(_kStreamQualityWifi, q);
  Future<void> setStreamQualityMobile(String q) =>
      _put(_kStreamQualityMobile, q);
  Future<void> setSmallArtOnMobile(bool on) => _put(_kSmallArtOnMobile, on);
  Future<void> setDownloadQuality(String q) => _put(_kDownloadQuality, q);
  Future<void> setStreamOnMobile(bool on) => _put(_kStreamOnMobile, on);
  Future<void> setDownloadOnMobile(bool on) => _put(_kDownloadOnMobile, on);

  // ── Lyrics ──────────────────────────────────────────────────────────────

  static const _kTranslateLyrics = 'lyrics.translate';

  /// Whether the lyrics show their translation.
  bool get translateLyrics => _bool(_kTranslateLyrics) ?? false;
  Future<void> setTranslateLyrics(bool on) => _put(_kTranslateLyrics, on);

  // ── Language ────────────────────────────────────────────────────────────

  static const _kLanguage = 'app.language';

  /// The code of the language chosen for the app; null until one is.
  String? get language => _string(_kLanguage);
  Future<void> setLanguage(String code) => _put(_kLanguage, code);

  // ── Volume ──────────────────────────────────────────────────────────────

  static const _kVolume = 'settings.volume';

  /// Last saved normalized volume [0.0, 1.0]. Defaults to 1.0.
  double get volume => _double(_kVolume) ?? 1.0;

  Future<void> setVolume(double v) => _put(_kVolume, v.clamp(0.0, 1.0));

  // ── Last playback position ──────────────────────────────────────────────

  static const _kLastPositionMs = 'settings.lastPositionMs';

  int get lastPositionMs => _int(_kLastPositionMs) ?? 0;

  Future<void> setLastPositionMs(int ms) =>
      _put(_kLastPositionMs, ms < 0 ? 0 : ms);

  // ── Panel layout ────────────────────────────────────────────────────────
  // Null = never set (callers use their default).

  static const _kSidebarExpanded = 'layout.sidebarExpanded';
  static const _kQueueWidth = 'layout.queueWidth';

  bool? get sidebarExpanded => _bool(_kSidebarExpanded);
  double? get queueWidth => _double(_kQueueWidth);

  Future<void> setSidebarExpanded(bool expanded) =>
      _put(_kSidebarExpanded, expanded);

  Future<void> setQueueWidth(double width) => _put(_kQueueWidth, width);

  // ── Miniplayer and bubble (desktop) ─────────────────────────────────────
  // Read through AppWindow, which checks they still fit on the screens.

  static const _kMiniPlace = 'window.mini';
  static const _kMiniSide = 'window.miniSide';
  static const _kBubblePlace = 'window.bubble';
  static const _kBubbleEdge = 'window.bubbleEdge';

  /// Where the miniplayer was left: left, top and side then.
  List<double>? get miniPlace => _doubles(_kMiniPlace);

  /// Its side now (it may have been resized beside the bubble since).
  double? get miniSide => _double(_kMiniSide);

  /// Where the bubble was let go: left and top.
  List<double>? get bubblePlace => _doubles(_kBubblePlace);

  /// The name of the screen's edge it's at.
  String? get bubbleEdge => _string(_kBubbleEdge);

  Future<void> setMiniPlace(List<double> place) => _put(_kMiniPlace, place);
  Future<void> setMiniSide(double side) => _put(_kMiniSide, side);
  Future<void> setBubblePlace(List<double> place, String edge) async {
    await _put(_kBubblePlace, place);
    await _put(_kBubbleEdge, edge);
  }

  // ── List order ──────────────────────────────────────────────────────────
  // Enum names; null = never set (callers use their default).

  static const _kLibrarySort = 'library.sort';
  static const _kLibrarySortAscending = 'library.sortAscending';
  static const _kPlaylistSort = 'playlists.sort';
  static const _kPlaylistSortAscending = 'playlists.sortAscending';

  String? get librarySort => _string(_kLibrarySort);
  bool? get librarySortAscending => _bool(_kLibrarySortAscending);
  String? get playlistSort => _string(_kPlaylistSort);
  bool? get playlistSortAscending => _bool(_kPlaylistSortAscending);

  Future<void> setLibrarySort(String sort, {required bool ascending}) async {
    await _put(_kLibrarySort, sort);
    await _put(_kLibrarySortAscending, ascending);
  }

  Future<void> setPlaylistSort(String sort, {required bool ascending}) async {
    await _put(_kPlaylistSort, sort);
    await _put(_kPlaylistSortAscending, ascending);
  }

  // ── Search history ──────────────────────────────────────────────────────

  static const _kSearchHistory = 'search.history';

  /// Most recent first.
  List<String> get searchHistory => _stringList(_kSearchHistory) ?? const [];

  Future<void> setSearchHistory(List<String> items) =>
      _put(_kSearchHistory, List.of(items));

  // ── API URL ─────────────────────────────────────────────────────────────

  static const _kApiUrl = 'settings.apiUrl';

  /// Whether this is a phone whose app comes with its own server (known at
  /// launch, not saved). Its music comes from that one, and a PC is only for
  /// sharing the library.
  bool ownServer = false;

  /// Where the music comes from: searching, streaming, downloading, lyrics.
  /// The app's own server may be at another port than its address says.
  String get apiUrl => LocalServer.instance.reached(serverAddress);

  /// The address of that server, as the user knows it.
  String get serverAddress => ownServer ? AppConfig.ownUrl : _typedServer;

  /// The PC the library is shared with, for syncing and remote control.
  /// Without a server of its own, the same one. Null: none was given.
  String? get pcUrl => ownServer && LocalServer.isHere(_typedServer)
      ? null
      : LocalServer.instance.reached(_typedServer);

  /// The address typed in Settings, else the compile-time one.
  String get _typedServer => _string(_kApiUrl) ?? AppConfig.apiUrl;

  /// A saved address on the server's old port gets the new one (once: the
  /// user can still type any port afterwards).
  Future<void> _moveToNewPort() async {
    final saved = Uri.tryParse(_string(_kApiUrl) ?? '');
    if (saved == null || !saved.hasPort) return;
    if (saved.port != AppConfig.oldApiPort) return;
    final moved = saved.replace(port: AppConfig.apiPort).toString();
    logI('[Settings] server address moved to port ${AppConfig.apiPort}');
    await setApiUrl(moved);
  }

  /// The address of the server on the PC.
  Future<void> setApiUrl(String url) => _put(_kApiUrl, url);

  // ── Songs folder (Windows) ──────────────────────────────────────────────

  static const _kSongsFolder = 'songs.folder';
  static const _kOldSongsFolder = 'songs.oldFolder';

  /// Where songs are saved (null: not decided yet, see SongsFolder).
  String? get songsFolder => _string(_kSongsFolder);
  Future<void> setSongsFolder(String path) => _put(_kSongsFolder, path);

  /// The folders they were moved from, while something is left in them. (A
  /// single one was saved before, as text.)
  List<String> get oldSongsFolders =>
      _stringList(_kOldSongsFolder) ?? [?_string(_kOldSongsFolder)];
  Future<void> setOldSongsFolders(List<String> paths) =>
      _put(_kOldSongsFolder, paths.isEmpty ? null : List.of(paths));

  // ── Shared library ──────────────────────────────────────────────────────

  static const _kSyncKey = 'sync.key';
  static const _kSyncRev = 'sync.rev';
  static const _kSyncRecent = 'sync.keepRecent';
  static const _kSyncAddresses = 'sync.addresses';

  /// This device's key from pairing with the PC (null: not paired).
  String? get syncKey => _string(_kSyncKey);
  Future<void> setSyncKey(String? key) => _put(_kSyncKey, key);

  /// How far this device has synced (the PC's change counter).
  int get syncRev => _int(_kSyncRev) ?? 0;
  Future<void> setSyncRev(int rev) => _put(_kSyncRev, rev);

  /// Every address the PC said it has ("host:port"), to look for it at.
  List<String> get syncAddresses => _stringList(_kSyncAddresses) ?? const [];
  Future<void> setSyncAddresses(List<String> all) =>
      _put(_kSyncAddresses, List.of(all));

  /// Keep the last songs heard from the PC on this device.
  bool? get syncKeepRecent => _bool(_kSyncRecent);
  Future<void> setSyncKeepRecent(bool on) => _put(_kSyncRecent, on);

  // ── Queue session ───────────────────────────────────────────────────────

  // Same key the queue used in SharedPreferences, so the import carries the
  // last session over.
  static const _kQueueSnapshot = 'queue.snapshot.v2';

  /// The last queue session as JSON (see QueuePersist).
  String? get queueSnapshot => _string(_kQueueSnapshot);

  Future<void> setQueueSnapshot(String? json) => _put(_kQueueSnapshot, json);

  // ── New versions ────────────────────────────────────────────────────────

  static const _kLatestVersion = 'version.latest';
  static const _kVersionLookedAt = 'version.lookedAt';
  static const _kDismissedVersion = 'version.dismissed';

  /// The last version of the app published, as last seen (null: none).
  String? get latestVersion => _string(_kLatestVersion);
  Future<void> setLatestVersion(String? v) => _put(_kLatestVersion, v);

  /// When that was looked up.
  DateTime? get versionLookedAt => switch (_int(_kVersionLookedAt)) {
    final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
    null => null,
  };
  Future<void> setVersionLookedAt(DateTime at) =>
      _put(_kVersionLookedAt, at.millisecondsSinceEpoch);

  /// The version whose notice the user closed.
  String? get dismissedVersion => _string(_kDismissedVersion);
  Future<void> setDismissedVersion(String? v) => _put(_kDismissedVersion, v);

  // ── Library backup ──────────────────────────────────────────────────────

  static const _kPendingRestore = 'backup.pendingRestore';

  /// What's left of a library being restored, as JSON (see
  /// LibraryBackupModel); null when there's nothing.
  String? get pendingRestore => _string(_kPendingRestore);

  Future<void> setPendingRestore(String? json) => _put(_kPendingRestore, json);
}

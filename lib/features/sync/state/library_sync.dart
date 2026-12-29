// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../../core/database/settings_service.dart';
import '../../../core/l10n/language.dart';
import '../../../core/platform/device_info.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/pc_finder.dart';
import '../../../core/models/song.dart';
import '../../downloads/data/storage_paths.dart';
import '../../../core/utils/logging.dart';
import '../../library/state/library_model.dart';
import '../../playlists/state/playlists_model.dart';
import '../data/pc_relay.dart';
import '../data/sync_store.dart';

/// How this device takes part in the shared library.
enum SyncRole {
  /// Not known yet (the PC hasn't answered).
  unknown,

  /// The PC itself (the server runs here): shows codes, pairs devices.
  pc,

  /// A device paired with the PC.
  paired,

  /// Not paired.
  off,
}

/// What a device (or the PC) said about itself on its last sync.
class DeviceDetails {
  const DeviceDetails({
    this.model,
    this.os,
    this.app,
    this.songs,
    this.downloaded,
    this.downloadedBytes,
    this.recent,
    this.recentBytes,
  });

  factory DeviceDetails.fromJson(Object? json) {
    final m = json is Map ? json : const {};
    String? text(String k) => m[k] is String ? m[k] as String : null;
    int? number(String k) => m[k] is num ? (m[k] as num).toInt() : null;
    return DeviceDetails(
      model: text('model') ?? text('name'),
      os: text('os'),
      app: text('app'),
      songs: number('songs'),
      downloaded: number('downloaded'),
      downloadedBytes: number('downloaded_bytes'),
      recent: number('recent'),
      recentBytes: number('recent_bytes'),
    );
  }

  /// A phone's maker and model, or the PC's name.
  final String? model;
  final String? os;
  final String? app;

  /// Songs in its library, songs with their audio there (and its size),
  /// and copies kept of songs heard from the PC.
  final int? songs;
  final int? downloaded;
  final int? downloadedBytes;
  final int? recent;
  final int? recentBytes;
}

DateTime? _time(Object? ms) =>
    ms is num ? DateTime.fromMillisecondsSinceEpoch(ms.toInt()) : null;

/// A device paired with the PC.
class PairedDevice {
  const PairedDevice({
    required this.id,
    required this.name,
    required this.lastSeen,
    this.pairedAt,
    this.lastSync,
    this.address,
    this.details = const DeviceDetails(),
  });

  factory PairedDevice.fromJson(Map d) => PairedDevice(
    id: d['id'] as String,
    name: d['name'] as String,
    lastSeen: _time(d['last_seen']) ?? DateTime.now(),
    pairedAt: _time(d['paired_at']),
    lastSync: _time(d['last_sync']),
    address: d['address'] as String?,
    details: DeviceDetails.fromJson(d['info']),
  );

  final String id;
  final String name;
  final DateTime lastSeen;
  final DateTime? pairedAt;
  final DateTime? lastSync;

  /// The address it last synced from.
  final String? address;
  final DeviceDetails details;
}

/// How the PC takes phones from the home network.
class PcSharing {
  const PcSharing({
    required this.on,
    this.everywhere = false,
    this.addresses = const [],
    this.firewall,
  });

  factory PcSharing.fromJson(Map j) => PcSharing(
    on: j['on'] == true,
    everywhere: j['everywhere'] == true,
    addresses: [...(j['addresses'] as List? ?? const []).whereType<String>()],
    firewall: switch (j['firewall']) {
      'open' => true,
      'blocked' => false,
      _ => null,
    },
  );

  final bool on;

  /// Its server takes phones over Tailscale even with this off.
  final bool everywhere;

  /// Where a phone finds it ("host:port"), the likeliest first.
  final List<String> addresses;

  /// Whether Windows lets phones reach it; null: it hasn't asked yet.
  final bool? firewall;
}

/// The PC as a paired device sees it.
typedef PcDetails = ({
  DeviceDetails details,
  DateTime? lastSync,
  DateTime? pairedAt,
});

/// The library shared with the PC: pairing with a code, and syncing songs
/// and playlists both ways (on start, every few minutes, and a few seconds
/// after a change here).
///
/// Each sync sends what changed here since the last one ([SyncStore.base]
/// against [SyncStore.snapshot]) and applies what other devices changed.
/// The PC keeps every item's latest change, so songs added on two devices
/// both stay and the newest name of a playlist wins.
class LibrarySync extends ChangeNotifier {
  LibrarySync({
    required SettingsService settings,
    required LibraryModel library,
    required PlaylistsModel playlists,
    SyncStore? store,
    http.Client? client,
    PcFinder? finder,
    Future<Directory> Function()? recentDir,
    int recentLimit = 500 << 20,
    DateTime Function()? clock,
    Duration every = const Duration(minutes: 2),
    Duration afterChange = const Duration(seconds: 4),
  }) : _settings = settings,
       _library = library,
       _playlists = playlists,
       _store = store ?? SyncStore(),
       _client = client ?? ApiClient(settings),
       _finder = finder,
       _clock = clock ?? DateTime.now,
       _recentDir = recentDir ?? _defaultRecentDir,
       _recentLimit = recentLimit,
       _every = every,
       _afterChange = afterChange;

  final SettingsService _settings;
  final LibraryModel _library;
  final PlaylistsModel _playlists;
  final SyncStore _store;
  final http.Client _client;

  /// Finds the PC in the network (null: its address is all there is).
  final PcFinder? _finder;
  final DateTime Function() _clock;
  final Duration _every;
  final Future<Directory> Function() _recentDir;

  /// Gets and saves a cover for a song from another device (its path).
  Future<String?> Function(String youtubeId)? coverFor;
  bool _fillingCovers = false;
  final int _recentLimit;

  static Future<Directory> _defaultRecentDir() async {
    if (Platform.isWindows) {
      final cache = await getApplicationCacheDirectory();
      return Directory(StoragePaths.join(cache.path, 'recent_from_pc'))
        ..createSync(recursive: true);
    }
    final base = await StoragePaths.appDownloadsDir();
    return Directory(StoragePaths.join(base.parent.path, 'recent_from_pc'))
      ..createSync(recursive: true);
  }

  /// Songs heard from the PC and kept here (by YouTube id).
  final _recent = <String, File>{};

  /// Whether songs heard from the PC are kept. On mobile data too: what
  /// sounds is the copy, so it costs nothing, and saves the next time.
  bool get _keepsRecent => _settings.syncKeepRecent ?? true;

  late final _relay = PcRelay(
    client: _client,
    dir: _recentDir,
    kept: (id) => _recent[id],
    mayKeep: () => _keepsRecent,
    onKept: (id, file) async {
      _recent[id] = file;
      await _trimRecent(file.parent);
      notifyListeners();
    },
  );
  final Duration _afterChange;

  SyncRole _role = SyncRole.unknown;
  bool _syncing = false;
  bool _again = false;
  bool _applying = false;
  DateTime? _lastSync;
  String? _error;
  Set<String> _onPc = const {};
  bool _reachable = false;
  bool _asked = false;
  PcDetails? _pc;
  Timer? _timer;
  Timer? _soon;
  bool _started = false;

  SyncRole get role => _role;

  @visibleForTesting
  SettingsService get settingsForTest => _settings;
  bool get isSyncing => _syncing;
  DateTime? get lastSync => _lastSync;

  /// Why the last sync failed (null: it didn't).
  String? get error => _error;

  /// Whether the PC answered the last time it was asked.
  bool get pcReachable => _reachable;

  /// Whether this paired device knows the PC isn't answering (it was
  /// asked and didn't): false until asked, at launch, so its songs aren't
  /// taken for out of reach in the first seconds.
  bool get pcAway => _asked && _role == SyncRole.paired && !_reachable;

  /// Asks the PC now whether it answers (a song from it doesn't load, or
  /// one out of reach was picked). True if it does. A change shows at
  /// once; back, it syncs.
  Future<bool> checkPc() async {
    if (_role != SyncRole.paired) return true;
    bool ok;
    try {
      await _client
          .get(Uri.parse('$_api/pair/check'), headers: _headers)
          .timeout(const Duration(seconds: 4));
      ok = true;
    } catch (_) {
      ok = false;
    }
    final changed = ok != _reachable || !_asked;
    _reachable = ok;
    _asked = true;
    if (changed) {
      notifyListeners();
      if (ok) {
        unawaited(syncNow());
      } else {
        unawaited(_lookForPc().then((moved) => moved ? syncNow() : null));
      }
    }
    return ok;
  }

  /// A paired device: what the PC said about itself, and when this device
  /// was paired (null until the PC answers).
  PcDetails? get pc => _pc;

  /// Whether [song] can't be heard now: its audio is on the PC, which isn't
  /// answering. With a server of its own, a phone streams it from YouTube
  /// meanwhile; only the PC's own files (not from YouTube) wait for it.
  /// Without [canStream] (mobile data, and Settings say no) nothing that
  /// isn't here can, wherever it comes from.
  bool outOfReach(Song song, {bool canStream = true}) =>
      song.isStream &&
      !hasRecent(song.youtubeId) &&
      (!canStream || pcAway && (!_settings.ownServer || song.isLocalImport));

  /// The PC's address this device uses.
  String get serverAddress => Uri.tryParse(_api)?.host ?? _api;

  /// Whether syncing is on (this is the PC, or a paired device).
  bool get isOn => _role == SyncRole.pc || _role == SyncRole.paired;

  /// Whether the PC has [youtubeId]'s audio.
  bool isOnPc(String youtubeId) => _onPc.contains(youtubeId);

  String get _api => _settings.pcUrl ?? '';
  String? get _key => _settings.syncKey;

  Map<String, String> get _headers => {
    'content-type': 'application/json',
    if (_key != null) 'authorization': 'Bearer $_key',
  };

  /// Where a paired device plays [youtubeId] from the PC (null: the PC
  /// doesn't have it, or can't be reached).
  String? audioUrl(String youtubeId) {
    if (_role != SyncRole.paired || !_reachable || !isOnPc(youtubeId)) {
      return null;
    }
    return '$_api/library/audio/${Uri.encodeComponent(youtubeId)}'
        '?key=${Uri.encodeQueryComponent(_key!)}';
  }

  /// Whether a copy of [youtubeId] heard from the PC is kept here.
  bool hasRecent(String youtubeId) => _recent.containsKey(youtubeId);

  /// Whether the player reads [url] from the PC, straight or keeping a copy.
  bool isFromPc(Uri url) =>
      _relay.isMine(url) ||
      (_settings.pcUrl != null && ApiClient.isServer(url, _api));

  /// Songs the PC didn't send in time, and when.
  final _leftPc = <String, DateTime>{};

  /// For a while [youtubeId] isn't taken from the PC, even if it answers
  /// again: on a network that comes and goes, the song would never start.
  void leavePcFor(String youtubeId) => _leftPc[youtubeId] = _clock();

  bool _leftPcFor(String youtubeId) {
    final at = _leftPc[youtubeId];
    if (at == null || _isLocalImport(youtubeId)) return false;
    if (_clock().difference(at) < const Duration(minutes: 1)) return true;
    _leftPc.remove(youtubeId);
    return false;
  }

  /// See [Song.isLocalImport]: only the PC has these.
  static bool _isLocalImport(String youtubeId) => youtubeId.startsWith('lcl');

  /// Where the player reads a song of the library that isn't downloaded
  /// here: its recent copy, else the PC (keeping a copy as it plays, see
  /// [PcRelay], if Settings say so). Null: neither (it
  /// streams from YouTube).
  String? sourceFor(String youtubeId) {
    final kept = _recent[youtubeId];
    if (kept != null) {
      if (kept.existsSync()) {
        unawaited(kept.setLastModified(_clock()).catchError((_) {}));
        return kept.path;
      }
      _recent.remove(youtubeId);
    }
    if (_leftPcFor(youtubeId)) return null;
    final url = audioUrl(youtubeId);
    if (url == null || !_keepsRecent) return url;
    return _relay.urlFor(youtubeId, url) ?? url;
  }

  /// Oldest heard first out, past the limit.
  Future<void> _trimRecent(Directory dir) async {
    final files = [
      for (final f in dir.listSync())
        if (f is File) (f, f.statSync()),
    ]..sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
    var total = 0;
    for (final (f, stat) in files) {
      total += stat.size;
      if (total > _recentLimit) {
        _recent.remove(f.uri.pathSegments.last);
        await f.delete();
      }
    }
  }

  Future<void> _loadRecent() async {
    try {
      final dir = await _recentDir();
      final parts = PcRelay.partsOf(dir); // cut short by the app closing
      if (parts.existsSync()) parts.deleteSync(recursive: true);
      for (final f in dir.listSync()) {
        if (f is File) _recent[f.uri.pathSegments.last] = f;
      }
    } catch (e) {
      logW('[Sync] recent copies: $e');
    }
  }

  /// Finds out this device's role, syncs, and keeps syncing.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    await _loadRecent();
    _library.addListener(_changedHere);
    _playlists.addListener(_changedHere);
    await rest(false);
  }

  /// Nobody looks and nothing plays (AppRest): it doesn't sync by itself.
  /// Back, it does at once: the PC may be somewhere else, or off.
  Future<void> rest(bool resting) async {
    _timer?.cancel();
    if (resting || !_started) return;
    _timer = Timer.periodic(_every, (_) => syncNow());
    await syncNow();
  }

  @override
  void dispose() {
    _library.removeListener(_changedHere);
    _playlists.removeListener(_changedHere);
    _timer?.cancel();
    _soon?.cancel();
    unawaited(_relay.close());
    super.dispose();
  }

  void _changedHere() {
    if (_applying || !isOn) return;
    _soon?.cancel();
    _soon = Timer(_afterChange, syncNow);
  }

  /// The PC's address is another one now. The pairing is kept: it may be
  /// the same PC.
  Future<void> pcChanged() async {
    _role = SyncRole.unknown;
    _reachable = false;
    _asked = false;
    _onPc = const {};
    _pc = null;
    _error = null;
    await syncNow();
  }

  Future<SyncRole> _findRole() async {
    // A phone with its own server only knows a PC once they're paired.
    if (_settings.ownServer && (_settings.pcUrl == null || _key == null)) {
      _reachable = false;
      return SyncRole.off;
    }
    var answer = await _whoAmI();
    // The PC may have another address now, and someone else its old one.
    if ((answer == null || answer.statusCode == 401) && await _lookForPc()) {
      answer = await _whoAmI();
    }
    _reachable = answer != null;
    if (answer == null) {
      // Unreachable: keep what was known (a paired device stays paired).
      if (_role != SyncRole.unknown) return _role;
      return _key != null ? SyncRole.paired : SyncRole.unknown;
    }
    if (answer.statusCode == 200) {
      final json = jsonDecode(utf8.decode(answer.bodyBytes)) as Map;
      if (json['device'] == 'pc') return SyncRole.pc;
      final pc = json['pc'] is Map ? json['pc'] as Map : const {};
      final me = json['me'] is Map ? json['me'] as Map : const {};
      _pc = (
        details: DeviceDetails.fromJson(pc['info']),
        lastSync: _time(pc['last_sync']),
        pairedAt: _time(me['paired_at']),
      );
      if (json['addresses'] case final List all) {
        await _settings.setSyncAddresses([...all.whereType<String>()]);
      }
      return SyncRole.paired;
    }
    if (answer.statusCode == 401) {
      if (_key != null) {
        // Unpaired on the PC: forget the key, keep the library.
        await _settings.setSyncKey(null);
        await _store.clearBase();
        await _settings.setSyncRev(0);
      }
      return SyncRole.off;
    }
    if (answer.statusCode == 404) return SyncRole.off; // an older server
    if (_role != SyncRole.unknown) return _role;
    return _key != null ? SyncRole.paired : SyncRole.unknown;
  }

  /// What the PC says this device is; null if it doesn't answer.
  Future<http.Response?> _whoAmI() async {
    try {
      return await _client
          .get(Uri.parse('$_api/pair/check'), headers: _headers)
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      return null;
    }
  }

  /// A phone with its own server: looks for the PC it's paired with in the
  /// network, and where it was before. True if it's at another address: the
  /// one used from now on.
  Future<bool> _lookForPc() async {
    final finder = _finder, key = _key;
    if (finder == null || key == null || !_settings.ownServer) return false;
    final now = _api;
    final found = await finder.find(
      key,
      known: {..._settings.syncAddresses, Uri.parse(now).authority}.toList(),
    );
    // Unpaired or typed another one meanwhile.
    if (found == null || found == now || _key != key || _api != now) {
      return false;
    }
    logI('[Sync] the PC is at another address now');
    await _settings.setApiUrl(found);
    return true;
  }

  /// Syncs now (or right after the sync running).
  Future<void> syncNow() async {
    if (_syncing) {
      _again = true;
      return;
    }
    _syncing = true;
    notifyListeners();
    try {
      do {
        _again = false;
        _role = await _findRole();
        _asked = true;
        if (_role == SyncRole.paired) await _relay.start();
        if (!isOn || !_reachable) break;
        await _sync();
      } while (_again);
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> _sync() async {
    final now = _clock().millisecondsSinceEpoch;
    final here = await _store.snapshot();
    final base = await _store.base();
    List<Map<String, Object?>> changed(
      String kind,
      Map<String, Object?> Function(String key, String? value) item,
    ) {
      final mine = here.byKind[kind]!;
      final last = base[kind]!;
      return [
        for (final e in mine.entries)
          if (last[e.key] != e.value) item(e.key, e.value),
        for (final k in last.keys)
          if (!mine.containsKey(k)) item(k, null),
      ];
    }

    final body = {
      'since': _settings.syncRev,
      'songs': changed(
        'songs',
        (id, v) => v == null
            ? {
                'id': id,
                'title': '-',
                'author': '-',
                'removed': true,
                'updated_at': now,
              }
            : {
                'id': id,
                ...jsonDecode(v) as Map<String, dynamic>,
                'updated_at': now,
              },
      ),
      'playlists': changed('playlists', (uid, v) {
        if (v == null) {
          return {'uid': uid, 'name': '-', 'removed': true, 'updated_at': now};
        }
        final at = here.playlistTimes[uid] ?? now;
        return {
          'uid': uid,
          ...jsonDecode(v) as Map<String, dynamic>,
          // Its details' own time: the newest name wins, not the last sync.
          'updated_at': at > now ? now : at,
        };
      }),
      'entries': changed('entries', (key, v) {
        final bar = key.indexOf('|');
        return {
          'playlist': key.substring(0, bar),
          'song': key.substring(bar + 1),
          'position': v == null ? 0 : int.parse(v),
          'removed': v == null,
          'updated_at': now,
        };
      }),
      if (_role == SyncRole.pc) 'files': here.files,
      'info': await _details(here.files),
    };
    final http.Response r;
    try {
      r = await _client
          .post(
            Uri.parse('$_api/library/sync'),
            headers: _headers,
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));
    } catch (e) {
      _reachable = false;
      _error = tr.couldntReachPc;
      logW('[Sync] $e');
      return;
    }
    if (r.statusCode != 200) {
      _error = tr.syncRefused(r.statusCode);
      logW('[Sync] ${r.statusCode} ${r.body}');
      return;
    }
    final json = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    List<Map<String, dynamic>> rows(String k) => [
      for (final x in json[k] as List? ?? const []) x as Map<String, dynamic>,
    ];
    final result = await _store.apply((
      songs: rows('songs'),
      playlists: rows('playlists'),
      entries: rows('entries'),
    ), sent: here);
    for (final path in result.deleteFiles) {
      await _store.deleteUnusedFile(path);
    }
    await _settings.setSyncRev((json['rev'] as num).toInt());
    _onPc = {for (final id in json['on_pc'] as List? ?? const []) id as String};
    _lastSync = _clock();
    _error = null;
    if (result.changed) await _reload();
    // Changed here meanwhile: it goes soon, not in a few minutes.
    if (await _store.hasChanges()) _changedHere();
    unawaited(_fillCovers());
  }

  /// What this device tells the other side about itself.
  Future<Map<String, Object?>> _details(Map<String, String> files) async {
    final me = await deviceInfo();
    var bytes = 0;
    for (final path in files.values) {
      try {
        bytes += await File(path).length();
      } catch (_) {}
    }
    var recentBytes = 0;
    for (final f in _recent.values) {
      try {
        recentBytes += await f.length();
      } catch (_) {}
    }
    return {
      'model': me.model,
      'os': me.os,
      'app': me.app,
      'songs': _library.songs.length,
      'downloaded': files.length,
      'downloaded_bytes': bytes,
      if (_role == SyncRole.paired) ...{
        'recent': _recent.length,
        'recent_bytes': recentBytes,
      },
    };
  }

  Future<void> _reload() async {
    _applying = true;
    try {
      await _library.load();
      await _playlists.refresh();
    } finally {
      _applying = false;
    }
  }

  /// Songs from other devices come without a cover (theirs is a file
  /// there): get them here, a few at a time.
  Future<void> _fillCovers() async {
    final get = coverFor;
    if (get == null || _fillingCovers) return;
    _fillingCovers = true;
    try {
      final missing = [
        for (final s in _library.songs)
          if (s.isStream && s.thumbnailUrl == null && !s.isLocalImport)
            s.youtubeId,
      ];
      var done = 0;
      for (final id in missing) {
        final path = await get(id);
        if (path == null) continue;
        await _store.setCover(id, path);
        if (++done % 10 == 0) await _reload();
      }
      if (done % 10 != 0) await _reload();
    } finally {
      _fillingCovers = false;
    }
  }

  // ── A song's file here ──────────────────────────────────────────────────

  /// Copies [song]'s audio from the PC to this device (no YouTube). False
  /// if the PC doesn't have it or can't be reached.
  Future<bool> copyFromPc(
    Song song, {
    Future<Directory> Function()? dir,
  }) async {
    final url = audioUrl(song.youtubeId);
    if (url == null) return false;
    try {
      final r = await _client
          .get(Uri.parse(url))
          .timeout(const Duration(minutes: 2));
      if (r.statusCode != 200 || r.bodyBytes.isEmpty) return false;
      final ext = switch (r.headers['content-type']?.split(';').first) {
        'audio/mp4' => 'm4a',
        'audio/mpeg' => 'mp3',
        'audio/webm' => 'webm',
        _ => 'opus',
      };
      final folder = await (dir ?? StoragePaths.appDownloadsDir)();
      final file = File(
        StoragePaths.join(folder.path, '${song.youtubeId}.$ext'),
      );
      await file.writeAsBytes(r.bodyBytes, flush: true);
      await _library.replaceFile(song.youtubeId, file.path);
      return true;
    } catch (e) {
      logW('[Sync] copy of ${song.youtubeId} from the PC: $e');
      return false;
    }
  }

  /// Deletes [song]'s file here; it stays in the library (on every
  /// device), playing from the PC.
  Future<void> removeDownload(Song song) async {
    if (song.isStream) return;
    await _store.forgetFile(song.youtubeId);
    await _store.deleteUnusedFile(song.filePath);
    await _library.load();
  }

  // ── Pairing ─────────────────────────────────────────────────────────────

  /// Pairs this device with the code the PC shows, at [address] if given
  /// (else the one known). Null when done, else why not (for the user).
  Future<String?> pair(
    String code, {
    required String name,
    String? address,
  }) async {
    try {
      if (address != null) await _settings.setApiUrl(address);
      final r = await _client
          .post(
            Uri.parse('$_api/pair'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'code': code, 'name': name}),
          )
          .timeout(const Duration(seconds: 15));
      final json = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      if (r.statusCode != 200) {
        final detail = json['detail'];
        // The server says it in English.
        if (r.statusCode == 429 ||
            detail is String && detail.startsWith('Too many')) {
          return tr.tooManyTries;
        }
        return r.statusCode == 400
            ? tr.wrongCode
            : tr.couldntPair(r.statusCode);
      }
      await _settings.setSyncKey(json['key'] as String);
      // Everything here is new to the PC: send it all.
      await _store.clearBase();
      await _settings.setSyncRev(0);
    } catch (e) {
      logW('[Sync] pairing failed: $e');
      return tr.couldntReachPcServer;
    }
    await syncNow();
    return null;
  }

  /// The PCs in this network that show a code to pair with now.
  Future<List<({String address, String name})>> pcsShowingCode() async =>
      await _finder?.showingCode() ?? const [];

  /// Stops syncing here (the library stays as it is).
  Future<void> unpair() async {
    await _settings.setSyncKey(null);
    await _settings.setSyncAddresses(const []);
    await _store.clearBase();
    await _settings.setSyncRev(0);
    _role = SyncRole.off;
    _onPc = const {};
    notifyListeners();
  }

  /// The PC only: whether phones come in from the home network. Null: its
  /// server doesn't say (it's from before, or it isn't on).
  Future<PcSharing?> sharing() => _sharing('GET');

  /// The PC only: lets them in or not. Null if it couldn't.
  Future<PcSharing?> setSharing(bool on) => _sharing('PUT', {'on': on});

  Future<PcSharing?> _sharing(String method, [Object? body]) async {
    try {
      final ask = http.Request(method, Uri.parse('$_api/sharing'))
        ..headers.addAll(_headers);
      if (body != null) ask.body = jsonEncode(body);
      final r = await http.Response.fromStream(
        await _client.send(ask),
      ).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      return PcSharing.fromJson(jsonDecode(utf8.decode(r.bodyBytes)) as Map);
    } catch (e) {
      logW('[Sync] sharing: $e');
      return null;
    }
  }

  /// The PC only: a code to pair a device, and its seconds left.
  Future<({String code, int seconds})?> newCode() async {
    try {
      final r = await _client
          .post(Uri.parse('$_api/pair/code'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final json = jsonDecode(r.body) as Map;
      return (
        code: json['code'] as String,
        seconds: (json['seconds'] as num).toInt(),
      );
    } catch (e) {
      logW('[Sync] code: $e');
      return null;
    }
  }

  /// The PC only: the devices paired with it.
  Future<List<PairedDevice>> devices() async {
    try {
      final r = await _client
          .get(Uri.parse('$_api/pair/devices'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return const [];
      return [
        for (final d in jsonDecode(utf8.decode(r.bodyBytes)) as List)
          PairedDevice.fromJson(d as Map),
      ];
    } catch (e) {
      logW('[Sync] devices: $e');
      return const [];
    }
  }

  /// The PC only: renames a paired device.
  Future<bool> renameDevice(String id, String name) async {
    try {
      final r = await _client
          .patch(
            Uri.parse('$_api/pair/devices/$id'),
            headers: _headers,
            body: jsonEncode({'name': name}),
          )
          .timeout(const Duration(seconds: 8));
      return r.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  /// The PC only: unpairs a device.
  Future<bool> unpairDevice(String id) async {
    try {
      final r = await _client
          .delete(Uri.parse('$_api/pair/devices/$id'))
          .timeout(const Duration(seconds: 8));
      return r.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
}

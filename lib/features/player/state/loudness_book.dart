// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database.service.dart';
import '../../../core/database/settings_service.dart';
import '../../../core/models/song.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/logging.dart';

/// A song's loudness: integrated (LUFS) and true peak (dBTP).
typedef Measured = ({double i, double peak});

/// Where a song's sound starts and stops (seconds; end null: to the end):
/// the silence at its ends is skipped.
typedef SoundEnds = ({double start, double? end});

/// Each song's loudness, measured by the server (api `shared/loudness.py`), and
/// the gain that plays it as loud as the rest.
///
/// Kept here by YouTube id (offline too), streamed songs included. Songs
/// not known yet are asked for in batches; the PC measures them in the
/// background (from its files, its stream cache, or fetching them), so the
/// ones still pending are asked for again a little later. The PC's own app
/// names its files, so the PC measures those without fetching anything.
///
/// A phone with its own server is its own PC here: it measures its songs.
/// The ones a PC has are asked to that one, which needs no YouTube for it.
/// Measuring takes a phone several seconds a song: a few at a time, and
/// only while the app is on screen; the ones playing now or next, always.
class LoudnessBook {
  LoudnessBook({
    required SettingsService settings,
    required bool Function() isOn,
    required bool Function() isPc,
    bool Function()? onlyHere,
    bool Function()? onScreen,
    bool Function(String youtubeId)? onPc,
    DatabaseService? db,
    http.Client? client,
    this.settle = const Duration(seconds: 2),
    this.retry = const Duration(seconds: 30),
    this.soonRetry = const Duration(seconds: 2),
  }) : _settings = settings,
       _isOn = isOn,
       _isPc = isPc,
       _onlyHere = onlyHere ?? (() => false),
       _onScreen = onScreen ?? (() => true),
       _onPc = onPc ?? ((_) => false),
       _db = db ?? DatabaseService(),
       _client = client ?? ApiClient(settings);

  /// The level every song is brought to unless Settings says otherwise:
  /// Spotify's "Normal".
  static const target = -14.0;

  /// A boost stops here, so the loudest instant doesn't clip.
  static const ceiling = -1.0;

  /// The gain (dB) that brings [m] to [level] (LUFS): down for loud songs,
  /// up for quiet ones only as far as their peak allows.
  static double gainOf(Measured m, {double level = target}) =>
      math.min(level - m.i, ceiling - m.peak);

  static const _batch = 500;

  /// The songs a phone measures ahead each time.
  static const aheadAtOnce = 3;

  final SettingsService _settings;
  final bool Function() _isOn;
  final bool Function() _isPc;

  /// Only the songs downloaded here are measured ahead (a phone on its own:
  /// the others would have to be fetched, with its battery and its data).
  final bool Function() _onlyHere;
  final bool Function() _onScreen;

  /// Whether another PC than the server in use has the song, and answers.
  final bool Function(String youtubeId) _onPc;
  final DatabaseService _db;
  final http.Client _client;

  /// Wait before asking (more songs may come), and before asking again for
  /// the ones the PC is still measuring.
  final Duration settle;
  final Duration retry;

  /// Asking again for a song playing now or next (the PC measures it as it
  /// arrives: a few seconds).
  final Duration soonRetry;
  static const _soonTries = 8;

  /// Songs just measured (the player may take the one playing).
  void Function(Set<String> ids)? onMeasured;

  final _known = <String, Measured>{};
  final _ends = <String, SoundEnds>{};
  final _wanted = <String>{};
  final _files = <String, String>{};

  /// Songs playing now or next, and how many times they were asked for.
  final _soon = <String, int>{};
  Timer? _timer;
  bool _asking = false;

  /// The loudness of a song, if measured.
  Measured? of(String id) => _known[id];

  /// Where a song's sound starts and stops, if measured.
  SoundEnds? endsOf(String id) => _ends[id];

  /// Measured all through (songs measured before the silence was are
  /// asked for again).
  bool _done(String id) => _known.containsKey(id) && _ends.containsKey(id);

  /// The gain for a song to sound at [level] (0 while it isn't measured).
  double gainFor(String id, {double level = target}) {
    final m = _known[id];
    return m == null ? 0 : gainOf(m, level: level);
  }

  /// Reads what was measured before.
  Future<void> load() async {
    try {
      final db = await _db.database;
      for (final r in await db.query('loudness')) {
        final id = r['id'] as String;
        _known[id] = (
          i: (r['i'] as num).toDouble(),
          peak: (r['peak'] as num).toDouble(),
        );
        if (r['soundStart'] case final num start) {
          _ends[id] = (
            start: start.toDouble(),
            end: (r['soundEnd'] as num?)?.toDouble(),
          );
        }
      }
    } catch (e) {
      logW('[Loudness] could not read: $e');
    }
  }

  /// Songs to know the loudness of (the library). Local imports only on the
  /// PC, which measures them from their files.
  void want(Iterable<Song> songs) {
    final pc = _isPc();
    for (final s in songs) {
      final id = s.youtubeId;
      if (_done(id)) continue;
      final file = pc && !s.isStream ? s.filePath : null;
      if (file == null && (s.isLocalImport || _onlyHere() && !_onPc(id))) {
        continue;
      }
      _wanted.add(id);
      if (file != null) _files[id] = file;
    }
    _schedule(settle);
  }

  /// A song playing now or next, maybe not in the library (streamed):
  /// asked for every couple of seconds until the PC has measured it.
  void wantId(String id) {
    if (_done(id) || id.startsWith('lcl')) return;
    _wanted.add(id);
    _soon.putIfAbsent(id, () => 0);
    _schedule(settle);
  }

  /// The shared library came on (paired, or the PC's server answered).
  void syncChanged() {
    if (_isOn() && _wanted.isNotEmpty) _schedule(settle);
  }

  void _schedule(Duration after) {
    if (_wanted.isEmpty || !_isOn()) return;
    _timer?.cancel();
    _timer = Timer(after, () => unawaited(ask()));
  }

  /// Asks for the songs wanted.
  @visibleForTesting
  Future<void> ask() async {
    if (_asking || !_isOn()) return;
    _asking = true;
    var pending = false;
    try {
      // The songs playing now or next first.
      final ids = [
        ..._soon.keys.where(_wanted.contains),
        ..._wanted.where((id) => !_soon.containsKey(id)),
      ];
      for (final id in _soon.keys) {
        _soon[id] = _soon[id]! + 1;
      }
      bool there(String id) => !_files.containsKey(id) && _onPc(id);
      final onPc = {...ids.where(there)};
      var here = [...ids.where((id) => !onPc.contains(id))];
      if (_onlyHere()) {
        final ahead = here.where((id) => !_soon.containsKey(id)).toList();
        final now = ahead.take(_onScreen() ? aheadAtOnce : 0).toSet();
        if (now.length < ahead.length) {
          here = [
            for (final id in here)
              if (now.contains(id) || _soon.containsKey(id)) id,
          ];
          // The rest, later: back on screen, if it isn't now.
          pending = _onScreen();
        }
      }
      for (final (server, asked) in [
        (_settings.apiUrl, here),
        if (_settings.pcUrl case final pc?) (pc, [...onPc]),
      ]) {
        try {
          for (var at = 0; at < asked.length; at += _batch) {
            final part = asked.sublist(at, math.min(at + _batch, asked.length));
            pending = await _askFor(server, part) || pending;
          }
        } catch (e) {
          logW('[Loudness] could not ask the server: $e');
          pending = true;
        }
      }
    } finally {
      _asking = false;
    }
    _soon.removeWhere(
      (id, tries) => !_wanted.contains(id) || tries >= _soonTries,
    );
    if (_soon.isNotEmpty) {
      _schedule(soonRetry);
    } else if (pending && (!_onlyHere() || _onScreen())) {
      _schedule(retry);
    }
  }

  /// One batch; whether some are still being measured.
  Future<bool> _askFor(String server, List<String> ids) async {
    final files = {
      for (final id in ids)
        if (_files[id] case final f? when File(f).existsSync()) id: f,
    };
    final r = await _client
        .post(
          Uri.parse('$server/loudness'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'ids': ids, if (files.isNotEmpty) 'files': files}),
        )
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
    final json = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    final songs = (json['songs'] as Map?) ?? const {};
    final pending = {...?(json['pending'] as List?)?.whereType<String>()};
    final fresh = <String, Measured>{};
    final ends = <String, SoundEnds>{};
    for (final MapEntry(:key, :value) in songs.entries) {
      if (key is! String || value is! Map) continue;
      final i = value['i'], peak = value['peak'];
      if (i is! num || peak is! num) continue;
      fresh[key] = (i: i.toDouble(), peak: peak.toDouble());
      if (value['start'] case final num start) {
        final end = value['end'];
        ends[key] = (
          start: start.toDouble(),
          end: end is num ? end.toDouble() : null,
        );
      }
    }
    // Only what's new: a song measured before comes again (its loudness)
    // while the PC measures its silence.
    final changed = {
      for (final MapEntry(:key, :value) in fresh.entries)
        if (_known[key] != value ||
            (ends.containsKey(key) && _ends[key] != ends[key]))
          key: value,
    };
    _known.addAll(fresh);
    _ends.addAll(ends);
    // What came, and what the PC couldn't measure (it tries again
    // tomorrow; the next launch asks again).
    for (final id in ids) {
      if (!pending.contains(id)) {
        _wanted.remove(id);
        _files.remove(id);
      }
    }
    if (changed.isNotEmpty) {
      onMeasured?.call(changed.keys.toSet());
      await _save(changed);
    }
    return pending.isNotEmpty;
  }

  Future<void> _save(Map<String, Measured> fresh) async {
    try {
      final db = await _db.database;
      final batch = db.batch();
      for (final MapEntry(:key, :value) in fresh.entries) {
        final ends = _ends[key];
        batch.insert('loudness', {
          'id': key,
          'i': value.i,
          'peak': value.peak,
          'soundStart': ends?.start,
          'soundEnd': ends?.end,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    } catch (e) {
      logW('[Loudness] could not save: $e');
    }
  }

  void dispose() => _timer?.cancel();
}

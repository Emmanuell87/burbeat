// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../../../core/database/settings_service.dart';
import '../../../core/utils/logging.dart';

/// Whether a newer Burbeat than this one is out. It's asked of GitHub, where
/// they're published, at most once a day; nothing is downloaded: the user is
/// taken to the page.
class NewVersion extends ChangeNotifier {
  NewVersion({
    required SettingsService settings,
    required this.current,
    http.Client? client,
    DateTime Function()? clock,
    String? file,
  }) : _settings = settings,
       _client = client ?? http.Client(),
       _clock = clock ?? DateTime.now,
       _file = file ?? (Platform.isAndroid ? '.apk' : '-setup.exe');

  static const _repo = 'Emmanuell87/burbeat';

  /// Where the last one is, for people.
  static final page = Uri.https('github.com', '/$_repo/releases/latest');
  static final _latest = Uri.https(
    'api.github.com',
    '/repos/$_repo/releases/latest',
  );

  /// Between two looks; [_again] when there was no answer.
  static const _every = Duration(days: 1);
  static const _again = Duration(hours: 1);

  /// This one: "1.0.0".
  final String current;

  final SettingsService _settings;
  final http.Client _client;
  final DateTime Function() _clock;

  /// How the file for this system ends: a version without it isn't for here.
  final String _file;

  AppLifecycleListener? _lifecycle;
  DateTime? _triedAt;
  bool _disposed = false;

  /// The version out, if it's newer than this one.
  String? get available {
    final v = _settings.latestVersion;
    return v != null && isNewer(v, current) ? v : null;
  }

  /// The one to tell about: [available], until the user closes the notice.
  String? get notice {
    final v = available;
    return v == _settings.dismissedVersion ? null : v;
  }

  /// Looks now, if it's time, and every time the app comes back on screen.
  void start() {
    _lifecycle = AppLifecycleListener(onShow: () => unawaited(look()));
    unawaited(look());
  }

  /// Not again for this version; Settings still shows it.
  Future<void> dismiss() async {
    await _settings.setDismissedVersion(available);
    if (!_disposed) notifyListeners();
  }

  Future<void> look() async {
    final now = _clock();
    if (!_due(_settings.versionLookedAt, now, _every) ||
        !_due(_triedAt, now, _again)) {
      return;
    }
    _triedAt = now;
    try {
      final r = await _client
          .get(
            _latest,
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'Burbeat',
            },
          )
          .timeout(const Duration(seconds: 15));
      // 404: none published.
      if (r.statusCode != 200 && r.statusCode != 404) {
        logW('[NewVersion] GitHub answered ${r.statusCode}');
        return;
      }
      final v = r.statusCode == 404 ? null : _versionIn(r.body);
      await _settings.setLatestVersion(v);
      await _settings.setVersionLookedAt(now);
      logI('[NewVersion] last one out: ${v ?? 'none'}, this is $current');
      if (!_disposed) notifyListeners();
    } catch (e) {
      logD('[NewVersion] no answer: $e');
    }
  }

  static bool _due(DateTime? last, DateTime now, Duration every) =>
      last == null ||
      now.difference(last) >= every ||
      last.isAfter(now); // the clock was moved back

  /// The version a release is of; null if it has nothing for this system.
  String? _versionIn(String body) {
    if (jsonDecode(body) case {
      'tag_name': final String tag,
      'assets': final List<Object?> assets,
    }) {
      final here = assets.any(
        (a) => a is Map && '${a['name']}'.toLowerCase().endsWith(_file),
      );
      final v = tag.startsWith('v') ? tag.substring(1) : tag;
      if (here && _parts(v) != null) return v;
    }
    return null;
  }

  /// "1.10.0" as numbers; null if it isn't one like that.
  static List<int>? _parts(String v) =>
      RegExp(r'^\d{1,6}\.\d{1,6}\.\d{1,6}$').hasMatch(v)
      ? [for (final n in v.split('.')) int.parse(n)]
      : null;

  static bool isNewer(String v, String than) {
    final a = _parts(v), b = _parts(than);
    if (a == null || b == null) return false;
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycle?.dispose();
    _client.close();
    super.dispose();
  }
}

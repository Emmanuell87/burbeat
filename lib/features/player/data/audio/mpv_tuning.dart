// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

/// Developer knobs for measuring mpv's CPU use on the phone (all off by
/// default, so normal builds don't change):
///
///   --dart-define=MPV_OPTS="cache=no;ao=audiotrack"
///       mpv properties set when the player starts (`;` between them).
///   --dart-define=MPV_DIAG=true
///       prints mpv's effective audio and cache settings (`[mpv]` lines in
///       logcat) a few seconds into each track. Builds with it also read,
///       from the app's external files folder (Android/data/<package>/files,
///       which adb can write):
///       - `mpv_opts.txt`: more properties, one `name=value` per line
///         (`#` starts a comment), applied after MPV_OPTS, so one build can
///         try several settings: change the file, restart the app;
///       - `autoplay`: if present, the restored song starts playing on
///         launch, so a test runs without touching the phone.
abstract final class MpvTuning {
  static const String _defined = String.fromEnvironment('MPV_OPTS');
  static const bool diag = bool.fromEnvironment('MPV_DIAG');

  /// What [report] reads: output driver and formats, OpenSL ES buffers,
  /// resampling, volume, cache.
  static const _reported = [
    'current-ao',
    'audio-codec-name',
    'audio-params',
    'audio-out-params',
    'volume',
    'af',
    'options/audio-buffer',
    'options/opensles-frames-per-enqueue',
    'options/opensles-buffer-size-in-ms',
    'options/audio-samplerate',
    'options/audio-format',
    'options/gapless-audio',
    'options/cache',
    'options/demuxer-max-bytes',
  ];

  static Future<Directory?> _dir() async =>
      Platform.isAndroid ? getExternalStorageDirectory() : null;

  static Map<String, String> _parse(Iterable<String> pairs) => {
    for (final raw in pairs)
      if (raw.split('#').first.trim() case final pair when pair.contains('='))
        pair.substring(0, pair.indexOf('=')).trim(): pair
            .substring(pair.indexOf('=') + 1)
            .trim(),
  };

  /// Options to set: MPV_OPTS, then (diag builds) `mpv_opts.txt`.
  static Future<Map<String, String>> _options() async {
    final opts = _parse(_defined.split(';'));
    if (diag) {
      final file = File('${(await _dir())?.path}/mpv_opts.txt');
      if (await file.exists()) opts.addAll(_parse(await file.readAsLines()));
    }
    return opts;
  }

  /// Sets the options on [player]. Await it before the first track opens:
  /// some (audio output, buffers) only apply when the output is created.
  static Future<void> apply(Player player) async {
    final native = player.platform;
    if (native is! NativePlayer || (_defined.isEmpty && !diag)) return;
    for (final MapEntry(:key, :value) in (await _options()).entries) {
      try {
        await native.setProperty(key, value);
        print('[mpv] set $key=$value');
      } catch (e) {
        print('[mpv] could not set $key=$value: $e');
      }
    }
  }

  /// Diag builds: whether the restored song should start on its own.
  static Future<bool> autoplay() async =>
      diag && await File('${(await _dir())?.path}/autoplay').exists();

  /// Prints mpv's effective settings (only with MPV_DIAG).
  static Future<void> report(Player player, String track) async {
    final native = player.platform;
    if (!diag || native is! NativePlayer) return;
    print('[mpv] --- $track');
    for (final name in _reported) {
      try {
        final value = await native.getProperty(name);
        print('[mpv] $name = ${value.isEmpty ? '(empty)' : value}');
      } catch (e) {
        print('[mpv] $name: unavailable ($e)');
      }
    }
  }
}

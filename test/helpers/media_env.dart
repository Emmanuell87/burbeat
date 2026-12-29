// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;

/// Test environment backed by the real player (libmpv) and real audio files.
///
/// Requirements (tests are skipped when missing):
/// - a Windows build of the app (provides `libmpv-2.dll`): `flutter build windows`
///   or a previous `flutter run -d windows`.
/// - `ffmpeg` on PATH, used to generate silent fixtures of known length.
class MediaEnv {
  MediaEnv._(this.dir, this.files);

  final Directory dir;

  /// Fixture id → (file path, exact length).
  final Map<String, ({String path, Duration length})> files;

  static String? _libmpvPath() {
    for (final mode in ['Debug', 'Profile', 'Release']) {
      final f = File(
        p.join('build', 'windows', 'x64', 'runner', mode, 'libmpv-2.dll'),
      );
      if (f.existsSync()) return f.absolute.path;
    }
    return null;
  }

  /// Where media_kit (debug only) keeps the address of its players for this
  /// process id.
  static File get addressFile => File(
    p.join(
      Directory.systemTemp.path,
      'com.alexmercerind.media_kit.NativeReferenceHolder.$pid',
    ),
  );

  static bool _hasFfmpeg() {
    try {
      return Process.runSync('ffmpeg', ['-version']).exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Why the environment can't run, or null if it can.
  static String? get skipReason {
    if (!Platform.isWindows) return 'player tests run on Windows only';
    if (_libmpvPath() == null) {
      return 'libmpv-2.dll not found — build the Windows app first';
    }
    if (!_hasFfmpeg()) return 'ffmpeg not found on PATH';
    return null;
  }

  /// Initializes media_kit and generates silent AAC fixtures of the given
  /// lengths (in seconds).
  static Future<MediaEnv> create(Map<String, int> lengthsSec) async {
    // One left by an older process with this same id would be read, and
    // crash (Windows gives the ids out again).
    if (addressFile.existsSync()) addressFile.deleteSync();
    MediaKit.ensureInitialized(libmpv: _libmpvPath());
    final dir = await Directory.systemTemp.createTemp('burbeat_media_');
    final files = <String, ({String path, Duration length})>{};
    for (final MapEntry(key: id, value: sec) in lengthsSec.entries) {
      final path = p.join(dir.path, '$id.m4a');
      final r = await Process.run('ffmpeg', [
        '-y', '-v', 'error', //
        '-f', 'lavfi', '-i', 'anullsrc=r=44100:cl=stereo',
        '-t', '$sec', '-c:a', 'aac', path,
      ]);
      if (r.exitCode != 0) {
        throw StateError('ffmpeg failed for $id: ${r.stderr}');
      }
      files[id] = (path: path, length: Duration(seconds: sec));
    }
    return MediaEnv._(dir, files);
  }

  Future<void> dispose() async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {
      // libmpv may still hold a handle briefly on Windows; temp dir is fine.
    }
  }
}

/// Whether [actual] matches [expected] within a decoder's rounding margin.
bool sameLength(Duration actual, Duration expected) =>
    (actual - expected).abs() <= const Duration(milliseconds: 600);

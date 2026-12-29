// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Developer probe for measuring the app's CPU use on the phone, on only
/// with `--dart-define=CPU_PROBE=true` (Android only).
///
/// Every [every] it writes one `[cpu]` line with:
/// - the clock (seconds; apps can't read /proc/uptime, and the wall clock
///   keeps counting while the phone sleeps, like uptime),
/// - the process's CPU ticks (1/100 s, threads that ended included),
/// - per thread name: CPU ticks / voluntary context switches (how often
///   the thread went to sleep, so about how often it woke up),
/// - how many events of each counted stream ([count]) reached Dart.
///
/// It runs inside the app, so it keeps going with the screen off, when the
/// wireless debugger is gone. The lines go to the log and to
/// `cpu_probe.txt` in the app's external files folder
/// (Android/data/<package>/files), which adb can pull afterwards.
abstract final class CpuProbe {
  static const bool enabled = bool.fromEnvironment('CPU_PROBE');

  static Timer? _timer;
  static File? _file;
  static final _events = <String, int>{};

  static Future<void> start({
    Duration every = const Duration(seconds: 30),
  }) async {
    if (!enabled || !Platform.isAndroid || _timer != null) return;
    final dir = await getExternalStorageDirectory();
    if (dir != null) {
      _file = File('${dir.path}/cpu_probe.txt')
        // Appended, so a restart doesn't erase an earlier measurement.
        ..writeAsStringSync(
          '# started ${DateTime.now()}\n',
          mode: FileMode.append,
        );
    }
    _sample();
    _timer = Timer.periodic(every, (_) => _sample());
  }

  /// Counts the events of [stream] under [name] (only while enabled).
  static void count(String name, Stream<Object?> stream) {
    if (!enabled) return;
    _events[name] = 0;
    stream.listen((_) => _events[name] = _events[name]! + 1);
  }

  static void _write(String line) {
    print(line);
    _file?.writeAsStringSync('$line\n', mode: FileMode.append);
  }

  /// utime + stime of a /proc stat line (fields after "(comm)", which may
  /// hold spaces).
  static int _ticks(String stat) {
    final f = stat.substring(stat.lastIndexOf(')') + 2).split(' ');
    return int.parse(f[11]) + int.parse(f[12]);
  }

  static final _voluntary = RegExp(
    r'^voluntary_ctxt_switches:\s+(\d+)',
    multiLine: true,
  );

  static void _sample() {
    try {
      final up = (DateTime.now().millisecondsSinceEpoch / 1000).toStringAsFixed(
        2,
      );
      final proc = _ticks(File('/proc/self/stat').readAsStringSync());
      final ticks = <String, int>{};
      final wakes = <String, int>{};
      var threads = 0;
      for (final task in Directory('/proc/self/task').listSync()) {
        try {
          final name = File(
            '${task.path}/comm',
          ).readAsStringSync().trim().replaceAll(' ', '_');
          final t = _ticks(File('${task.path}/stat').readAsStringSync());
          final status = File('${task.path}/status').readAsStringSync();
          final w = int.parse(_voluntary.firstMatch(status)?.group(1) ?? '0');
          ticks[name] = (ticks[name] ?? 0) + t;
          wakes[name] = (wakes[name] ?? 0) + w;
          threads++;
        } catch (_) {
          // The thread ended while being read.
        }
      }
      final names = ticks.keys.toList()
        ..sort((a, b) => ticks[b]!.compareTo(ticks[a]!));
      final parts = names
          .where((n) => ticks[n]! > 0 || wakes[n]! > 0)
          .map((n) => '$n=${ticks[n]}/${wakes[n]}')
          .join(',');
      final ev = _events.entries.map((e) => '${e.key}=${e.value}').join(',');
      _write(
        '[cpu] ${DateTime.now()} up=$up proc=$proc n=$threads ev=$ev | $parts',
      );
    } catch (e) {
      _write('[cpu] failed: $e');
    }
  }
}

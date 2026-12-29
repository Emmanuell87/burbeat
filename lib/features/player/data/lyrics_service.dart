// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'package:http/http.dart' as http;

class LyricLine {
  final Duration time;
  final String text;
  const LyricLine({required this.time, required this.text});
}

/// A song's lyrics from one source: timed (LRC text) and plain, either
/// or both.
typedef FoundLyrics = ({String? synced, String? plain});

/// Lyrics in another language: [lines] has one for each line, empty where
/// there's nothing to add; null if they were in that language already.
class LyricsTranslation {
  const LyricsTranslation(this.lines);

  final List<String>? lines;

  /// From the server's answer, or [toJson]'s; throws if it's neither.
  factory LyricsTranslation.fromJson(Object? json) => LyricsTranslation(
    ((json as Map<String, dynamic>)['lines'] as List?)?.cast<String>().toList(),
  );

  Map<String, Object?> toJson() => {'lines': lines};
}

class LyricsService {
  static const _base = 'https://lrclib.net/api';

  /// LRCLib lookup URL for the given track.
  Uri buildUri(String artist, String title, {Duration? duration}) {
    final params = <String, String>{'artist_name': artist, 'track_name': title};
    if (duration != null) {
      params['duration'] = duration.inSeconds.toString();
    }
    return Uri.parse('$_base/get').replace(queryParameters: params);
  }

  /// The song's lyrics on LRCLIB, timed and plain (each one null if it
  /// hasn't it); null if LRCLIB doesn't have the song. Asked with its
  /// length: without it LRCLIB may answer another version of it (an edit,
  /// a live one), whose lines aren't the same.
  Future<FoundLyrics?> fetch(
    String artist,
    String title, {
    Duration? duration,
  }) async {
    final uri = buildUri(artist, title, duration: duration);

    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;

      final json =
          jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      String? text(String key) => switch (json[key]) {
        final String s when s.trim().isNotEmpty => s,
        _ => null,
      };
      return (synced: text('syncedLyrics'), plain: text('plainLyrics'));
    } catch (_) {
      return null;
    }
  }

  static final _timed = RegExp(
    r'^\s*\[\d{2}:\d{2}\.\d{2,3}\]',
    multiLine: true,
  );

  /// Whether [lyrics] are timed (LRC), not plain text.
  static bool isTimed(String lyrics) => _timed.hasMatch(lyrics);

  /// Plain lyrics as lines (no times).
  List<LyricLine> parsePlain(String text) => [
    for (final line in text.trim().split('\n'))
      LyricLine(time: Duration.zero, text: line.trim()),
  ];

  /// The lines, by time: some files have a few out of order (an empty line's
  /// time, usually), and the line being sung is looked for in order.
  List<LyricLine> parseLrc(String lrc) {
    final result = <LyricLine>[];
    final re = RegExp(r'^\[(\d{2}):(\d{2})\.(\d{2,3})\](.*)$');

    for (final raw in lrc.split('\n')) {
      final m = re.firstMatch(raw.trim());
      if (m == null) continue;

      final min = int.parse(m.group(1)!);
      final sec = int.parse(m.group(2)!);
      final csStr = m.group(3)!;
      final ms = csStr.length == 2 ? int.parse(csStr) * 10 : int.parse(csStr);
      final text = m.group(4)!.trim();

      result.add(
        LyricLine(
          time: Duration(minutes: min, seconds: sec, milliseconds: ms),
          text: text,
        ),
      );
    }

    // Dart's sort may swap lines with the same time.
    final order = [for (final (i, line) in result.indexed) (line.time, i)]
      ..sort((a, b) {
        final byTime = a.$1.compareTo(b.$1);
        return byTime != 0 ? byTime : a.$2 - b.$2;
      });
    return [for (final (_, i) in order) result[i]];
  }
}

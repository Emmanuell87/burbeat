// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import '../l10n/language.dart';

/// Why YouTube didn't give a song, as the server names it
/// (shared/refusals.py).
enum YoutubeRefusal {
  /// It takes this connection for a robot, or says it asked for too much:
  /// no song comes for a while.
  blocked,

  /// Only for signed-in adults.
  age,

  /// Private, deleted, or not for this country.
  unavailable,

  /// No internet where the server is, or YouTube doesn't answer.
  offline,
  other;

  static YoutubeRefusal? byName(Object? name) =>
      name is String ? values.asNameMap()[name] : null;

  /// Whether the next song would fail the same way.
  bool get stopsAll => this == blocked || this == offline;

  /// For the user, about the song called [title] (null: not known).
  String message([String? title]) {
    final song = title == null ? tr.thisSong : '"$title"';
    return switch (this) {
      blocked => tr.youtubeBlocked,
      age => tr.songForAdults(song),
      unavailable => tr.songUnavailable(song),
      offline => tr.youtubeOffline,
      other => tr.youtubeRefused(song),
    };
  }
}

class YoutubeRefusedException implements Exception {
  const YoutubeRefusedException(this.why);

  final YoutubeRefusal why;

  @override
  String toString() => 'YoutubeRefusedException: ${why.name}';
}

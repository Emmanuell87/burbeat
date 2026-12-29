// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

/// After a jump in the song, keeps the position shown where the user asked
/// for until the song gets there.
///
/// For a moment the player's reports disagree: the last ones from before the
/// jump, and on a phone, right after it, a position a little short of it (it
/// takes off the time the sound needs to come out of the speaker). A lyrics
/// line starts exactly where its tap jumps to, so that little made the line
/// before it the current one for a moment.
class SeekHold {
  SeekHold({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// How long after the jump the reports are looked at: longer than the
  /// sound takes to come out, also on Bluetooth headphones.
  static const window = Duration(milliseconds: 1500);

  /// A report this far past where the song could be by now is from before
  /// the jump.
  static const _margin = Duration(milliseconds: 300);

  Duration? _to;
  DateTime? _at;

  void seeked(Duration to) {
    _to = to;
    _at = _clock();
  }

  void clear() => _to = _at = null;

  /// The position to show for one the player reports.
  Duration shown(Duration reported) {
    final to = _to;
    if (to == null) return reported;
    final since = _clock().difference(_at!);
    if (since >= window) {
      clear();
      return reported;
    }
    return reported < to || reported > to + since + _margin ? to : reported;
  }
}

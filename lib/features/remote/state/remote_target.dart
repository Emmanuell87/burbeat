// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import '../../../core/models/song.dart';
import '../../player/models/repeat_mode.dart';
import '../../queue/state/queue_state.model.dart';

/// Another device this one controls (remote control, like Spotify
/// Connect): while the player and the queue have one, what the user does
/// is sent there instead of played here.
abstract interface class RemoteTarget {
  void play();
  void pause();
  void seek(Duration to);

  /// Whether that device has a volume of its own in the app (the PC).
  bool get hasVolume;
  void setVolume(double value);

  void next();
  void previous();
  void setShuffle(bool on);
  void setRepeat(RepeatMode mode);

  /// A tap in its queue: the song [id], at [index] of the queue as it
  /// shows.
  void jump(int index, String id);
  void jumpUpNext(int index, String id);

  /// A song picked from a list: the list plays there from [index].
  void load(
    List<Song> songs, {
    int index = 0,
    bool shuffled = false,
    QueueSource? from,
  });

  void addUpNext(Song song);
  void clearUpNext();
  void playNext(Song song);

  /// [song] left the library: off the queue there too (the music moves on
  /// if it was playing).
  void remove(Song song);

  /// A row of its queue dragged [from] one place [to] another: in the
  /// queue as it shows ([upNext] false: the songs with the one playing),
  /// or in its Up Next. [id] is the song dragged: if that queue changed
  /// meanwhile, nothing moves.
  void moveInQueue({
    required bool upNext,
    required int from,
    required int to,
    required String id,
  });

  /// A row of its queue taken off (indexes as in [moveInQueue]).
  void dropFromQueue({
    required bool upNext,
    required int index,
    required String id,
  });
}

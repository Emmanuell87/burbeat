// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/models/song.dart';

/// Stable-identity wrapper around a [Song] for use as the item type in
/// `AnimatedReorderableListView` / `ReorderableAnimatedListImpl`.
///
/// The library diffs the list via an `isSameItem(a, b)` callback and requires
/// every visible item to carry a unique `Key`. Comparing by `Song.youtubeId`
/// alone breaks when the same song appears twice in the queue (duplicates →
/// "Multiple widgets used the same GlobalKey"). Each [QueueSlot] instead owns a
/// process-unique [id] so duplicates are addressed independently and identity
/// survives reorder/insert/remove.
///
/// Sections keep a `List<QueueSlot>` mirror of the queue model and re-sync it
/// preserving ids (see `syncSlots`) so the library sees correct
/// insert/remove/move operations instead of a full replacement.
class QueueSlot {
  static int _nextId = 0;

  final int id;
  final Song song;

  QueueSlot(this.song) : id = _nextId++;
}

/// Re-sync [current] (the existing slot mirror) against [songs] (fresh from the
/// queue model), preserving slot ids for songs that are still present so the
/// animated list diff sees minimal insert/remove/move operations.
///
/// Matching is by **object identity** (`identical`), NOT content. The model
/// guarantees a distinct [Song] instance per queue position (base rows come
/// from distinct DB reads; Up Next clones on enqueue), so identity uniquely
/// pins each position even when two entries share a `youtubeId`. Content-based
/// matching is ambiguous for duplicates and mis-assigns ids (the classic
/// "remove the front, the back disappears" bug).
List<QueueSlot> syncSlots(List<QueueSlot> current, List<Song> songs) {
  final used = <int>{};
  final next = <QueueSlot>[];
  for (final song in songs) {
    QueueSlot? reused;
    for (final slot in current) {
      if (!used.contains(slot.id) && identical(slot.song, song)) {
        reused = slot;
        break;
      }
    }
    if (reused != null) {
      used.add(reused.id);
      next.add(reused);
    } else {
      next.add(QueueSlot(song));
    }
  }
  return next;
}

/// Where a row dropped by `ReorderableAnimatedListImpl` goes, among
/// [length] rows: the list already gives the row's final place (the one it
/// was dropped on), not Flutter's "before this one" (where dropping at the
/// end is `length`). So it's taken as it is; only kept inside the list (its
/// screen-reader "move to the end" says `length`).
///
/// Taking it as Flutter's (one less when moving down) left a row dragged
/// to the end one place short, and one dragged down a single place where
/// it was.
int queueDropIndex(int to, int length) => to.clamp(0, length - 1);

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:animated_reorderable_list/animated_reorderable_list.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/queue/widgets/queue_compact.dart';
import 'package:burbeat/features/queue/widgets/queue_fly_orchestrator.dart';
import 'package:burbeat/features/queue/widgets/queue_item_tile.widget.dart';
import 'package:burbeat/features/queue/widgets/queue_section_header.dart';
import 'package:burbeat/features/queue/widgets/queue_slot.dart';

import '../../../core/l10n/language.dart';

/// The "Up Next" sliver group: header (+ Clear) and the user-priority queue
/// rendered with the library's reorderable animated list (auto-diffed inserts,
/// removes, and drag-reorder).
///
/// Per the library's intended usage, this section OWNS its `_slots` list and
/// mutates it precisely in the action handlers (play/remove/reorder). It only
/// reconciles against the model via [syncSlots] for changes it didn't initiate
/// (enqueue elsewhere, clear, previous() prepend, base load…). Content-based
/// reconciliation can't disambiguate duplicate songs, so the precise handler
/// mutations are what keep duplicates correct.
class QueueUpNextSection extends StatefulWidget {
  const QueueUpNextSection({super.key, required this.npKey});

  /// Now Playing rect source — fly destination for a tap-to-play.
  final GlobalKey npKey;

  @override
  State<QueueUpNextSection> createState() => QueueUpNextSectionState();
}

class QueueUpNextSectionState extends State<QueueUpNextSection> {
  List<QueueSlot> _slots = const [];

  /// The rows on screen, by slot.
  final _rows = <int, BuildContext>{};

  /// Rows swiped away (touch): already off screen, so their leaving copy
  /// stays hidden while the list closes the gap.
  final _swiped = ValueNotifier<Set<int>>(const {});

  @override
  void dispose() {
    _swiped.dispose();
    super.dispose();
  }

  // ── Public API (called by the view's queue listener) ───────────────────────

  Rect? rectOf(QueueSlot slot) => _rectOf(_rows[slot.id]);

  /// The row of this very [song] (not another with the same id).
  QueueSlot? slotOf(Song song) =>
      _slots.where((s) => identical(s.song, song)).firstOrNull;

  // ── Helpers ─────────────────────────────────────────────────────────────────

  Rect? _rectOf(BuildContext? ctx) {
    if (ctx == null || !ctx.mounted) return null;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return null;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return null;
    return box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final queue = context.watch<QueueStateModel>();
    // `read`, not `watch`: per-row opacity reacts via each row's own
    // ListenableBuilder, so the section needn't rebuild on every fly tick.
    final fly = context.read<QueueFlyOrchestrator>();

    // Reconcile against the model for externally-driven changes. Handler
    // mutations have already updated `_slots`, so this is a no-op for those.
    _slots = syncSlots(_slots, queue.upNext);
    final ids = {for (final s in _slots) s.id};
    _rows.removeWhere((id, _) => !ids.contains(id));

    final isEmpty = queue.upNext.isEmpty;

    // Always render the group (header collapses via AnimatedSize, the list
    // self-collapses its last item's exit) so emptying Up Next reflows the
    // sections below smoothly instead of jumping.
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: AnimatedSize(
            duration: QueueFlyOrchestrator.kFly,
            alignment: Alignment.topCenter,
            curve: Curves.easeInOutCubic,
            child: isEmpty
                ? const SizedBox(width: double.infinity)
                : QueueSectionHeaderContent(
                    title: tr.upNext,
                    trailing: TextButton(
                      onPressed: queue.clearUpNext,
                      child: Text(tr.clear),
                    ),
                  ),
          ),
        ),
        ReorderableAnimatedListImpl<QueueSlot>(
          items: _slots,
          scrollDirection: Axis.vertical,
          isSameItem: (a, b) => a.id == b.id,
          insertDuration: const Duration(milliseconds: 80),
          // Short content-fade so exits never overlap within one nav step
          // (see Next-from section for the rationale).
          removeDuration: const Duration(milliseconds: 70),
          buildDefaultDragHandles: false,
          // A long press is the row's menu (touch), not a drag: only the
          // ≡ zone (touch) or the text (desktop) starts one. The list can't
          // turn its own long-press drag off, so it waits longer than a
          // long press (0.5 s), which wins first.
          dragStartDelay: const Duration(seconds: 1),
          // Lit over what the list sits on (the player's color in
          // landscape, the sheet's elsewhere).
          proxyDecorator: (child, i, animation) => queueDragProxy(
            child,
            i,
            animation,
            background: Material.maybeOf(context)?.color,
          ),
          onReorder: (oldIndex, newIndex) {
            newIndex = queueDropIndex(newIndex, _slots.length);
            if (newIndex == oldIndex) return;
            setState(() {
              final next = List.of(_slots);
              next.insert(newIndex, next.removeAt(oldIndex));
              _slots = next;
            });
            queue.moveUpNext(oldIndex, newIndex);
          },
          insertItemBuilder: _enterTransition,
          removeItemBuilder: _exitTransition,
          itemBuilder: (ctx, index) => _buildItem(index, queue, fly),
        ),
      ],
    );
  }

  Widget _buildItem(
    int index,
    QueueStateModel queue,
    QueueFlyOrchestrator fly,
  ) {
    final slot = _slots[index];
    // Read here, not in the row: a dragged row is built in the overlay,
    // outside the queue (and its [QueueCompact]).
    final compact = QueueCompact.of(context);
    final content = Builder(
      builder: (tileCtx) {
        _rows[slot.id] = tileCtx;
        // The list wraps the whole row in a long-press drag listener (touch);
        // `reorderIndex` adds immediate drag from the text area on desktop.
        final tile = QueueItemTile(
          compact: compact,
          song: slot.song,
          isCurrent: false,
          reorderIndex: index,
          showUpNextBadge: true,
          onTap: () => _play(tileCtx, index, slot, queue, fly),
          onPlayNext: () => queue.enqueueUpNext(slot.song),
          onRemove: () => _remove(index, queue),
          onSwipedAway: () => _swipedAway(index, slot, queue),
        );
        // Source-hide: while this row is the fly target, render it invisible
        // so only the overlay copy shows. The cached exit widget keeps this
        // ListenableBuilder so it stays hidden through its collapse too.
        return ListenableBuilder(
          listenable: Listenable.merge([fly, _swiped]),
          builder: (_, child) => Opacity(
            opacity:
                fly.isSlotConsumed(slot.id) || _swiped.value.contains(slot.id)
                ? 0.0
                : 1.0,
            child: child,
          ),
          child: tile,
        );
      },
    );
    // RepaintBoundary isolates each row's raster so a sibling's exit/reposition
    // (common with duplicates sharing the same image) doesn't force a repaint
    // that flickers this row.
    return KeyedSubtree(
      key: ValueKey('upnext_${slot.id}'),
      child: RepaintBoundary(child: content),
    );
  }

  void _play(
    BuildContext tileCtx,
    int index,
    QueueSlot slot,
    QueueStateModel queue,
    QueueFlyOrchestrator fly,
  ) {
    final source = _rectOf(tileCtx);
    final dest = _rectOf(widget.npKey.currentContext);

    // Precisely mirror the upcoming model mutation BEFORE it happens so the
    // animated-list diff is unambiguous for duplicate songs. playNowFromUpNext
    // discards the items the user skipped over (0..index-1) AND the played one
    // (index) → removeRange(0, index+1).
    setState(() => _slots = List.of(_slots)..removeRange(0, index + 1));

    if (source == null || dest == null) {
      queue.playNowFromUpNext(index);
      return;
    }
    fly.forwardFly(
      flyingSong: slot.song,
      flyingSlotId: slot.id,
      source: source,
      dest: dest,
      oldCurrent: queue.current,
      overlayContext: context,
      showUpNextBadge: true,
      queueMutate: () => queue.playNowFromUpNext(index),
    );
  }

  void _remove(int index, QueueStateModel queue) {
    setState(() => _slots = List.of(_slots)..removeAt(index));
    queue.removeUpNextAt(index);
  }

  void _swipedAway(int index, QueueSlot slot, QueueStateModel queue) {
    _swiped.value = {..._swiped.value, slot.id};
    _remove(index, queue);
  }
}

// NOTE: the library already wraps both builders in its own SizeTransition
// (a fixed 300ms size controller that opens/closes the row's layout space
// first). Adding our own SizeTransition here double-sizes and delays the real
// space change — so we only do the fade.

/// Fade in (insert). `animation` runs 0 → 1.
Widget _enterTransition(Widget child, Animation<double> animation) {
  return FadeTransition(opacity: animation, child: child);
}

/// Fade out (remove). `animation` runs 1 → 0.
Widget _exitTransition(Widget child, Animation<double> animation) {
  return FadeTransition(opacity: animation, child: child);
}

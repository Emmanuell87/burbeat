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

/// The "Next from: <source>" sliver group: header (+ shuffle badge) and the base
/// queue tail rendered with the library's reorderable animated list.
///
/// Items mirror `queue.baseActive.sublist(queue.baseIndex + 1)`. The section
/// OWNS `_slots` and mutates it precisely in handlers (so duplicate songs stay
/// correctly identified); [syncSlots] only reconciles externally-driven
/// changes.
class QueueNextFromSection extends StatefulWidget {
  const QueueNextFromSection({super.key, required this.npKey});

  /// Now Playing rect source — fly destination for a tap-to-play.
  final GlobalKey npKey;

  @override
  State<QueueNextFromSection> createState() => QueueNextFromSectionState();
}

class QueueNextFromSectionState extends State<QueueNextFromSection> {
  List<QueueSlot> _slots = const [];

  final _titleKey = GlobalKey();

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

  /// Where the first row is once its place opened: under the title, that
  /// opens too when the list was empty. Null out of sight.
  Rect? landingRect() {
    final title = _rectOf(_titleKey.currentContext);
    if (title == null) return null;
    final height = _slots.isEmpty ? null : rectOf(_slots.first)?.height;
    if (height == null) return null;
    return title.bottomLeft & Size(title.width, height);
  }

  Rect? rectOf(QueueSlot slot) => _rectOf(_rows[slot.id]);

  /// The row of this very [song] (not another with the same id).
  QueueSlot? slotOf(Song song) =>
      _slots.where((s) => identical(s.song, song)).firstOrNull;

  // ── Helpers ─────────────────────────────────────────────────────────────────

  int _offset(QueueStateModel queue) =>
      (queue.baseIndex + 1).clamp(0, queue.baseActive.length);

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
    final fly = context.read<QueueFlyOrchestrator>();
    final theme = Theme.of(context);

    final off = _offset(queue);
    final tail = queue.baseActive.sublist(off);
    _slots = syncSlots(_slots, tail);
    final ids = {for (final s in _slots) s.id};
    _rows.removeWhere((id, _) => !ids.contains(id));

    final isEmpty = tail.isEmpty;

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: AnimatedSize(
            key: _titleKey,
            duration: QueueFlyOrchestrator.kFly,
            alignment: Alignment.topCenter,
            curve: Curves.easeInOutCubic,
            child: isEmpty
                ? const SizedBox(width: double.infinity)
                : QueueSectionHeaderContent(
                    // Where the queue came from, when known
                    // ("Next from: Gym").
                    title: switch (queue.playingFrom) {
                      final from? => tr.nextFrom(placeShown(from).name),
                      null => tr.nextInQueue,
                    },
                    trailing: ShuffleBadge(
                      shuffleOn: queue.shuffleEnabled,
                      theme: theme,
                    ),
                  ),
          ),
        ),
        ReorderableAnimatedListImpl<QueueSlot>(
          items: _slots,
          scrollDirection: Axis.vertical,
          isSameItem: (a, b) => a.id == b.id,
          // Content fade-in for inserts (runs AFTER the library's ~300ms
          // size-open). Kept short so insert (~380ms) fits within one nav
          // step (400ms) → rapid Back never overlaps inserts; back-fly rows
          // settle around the overlay landing; enqueues feel snappy.
          insertDuration: const Duration(milliseconds: 80),
          // Short content-fade so the exit (this + library size-collapse ~300ms
          // ≈ 370ms) fits within one nav step → no overlap, no stale-row flash.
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
            final base = _offset(queue);
            queue.moveBase(base + oldIndex, base + newIndex);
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
          onTap: () => _play(tileCtx, index, slot, queue, fly),
          onPlayNext: () => queue.enqueueUpNext(slot.song),
          onRemove: () => _remove(index, queue),
          onSwipedAway: () => _swipedAway(index, slot, queue),
        );
        return ListenableBuilder(
          listenable: Listenable.merge([fly, _swiped]),
          builder: (_, child) => Opacity(
            opacity:
                fly.isSlotConsumed(slot.id) ||
                    fly.isLanding(slot.song) ||
                    _swiped.value.contains(slot.id)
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
      key: ValueKey('nfq_${slot.id}'),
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
    final baseIndex = _offset(queue) + index;
    final source = _rectOf(tileCtx);
    final dest = _rectOf(widget.npKey.currentContext);

    // playAt advances the current to this row, so every row at/above it leaves
    // the tail (the skipped ones + the played one) → removeRange(0, index+1).
    setState(() => _slots = List.of(_slots)..removeRange(0, index + 1));

    if (source == null || dest == null) {
      queue.playAt(baseIndex);
      return;
    }
    fly.forwardFly(
      flyingSong: slot.song,
      flyingSlotId: slot.id,
      source: source,
      dest: dest,
      oldCurrent: queue.current,
      overlayContext: context,
      showUpNextBadge: false,
      queueMutate: () => queue.playAt(baseIndex),
    );
  }

  void _remove(int index, QueueStateModel queue) {
    final baseIndex = _offset(queue) + index;
    setState(() => _slots = List.of(_slots)..removeAt(index));
    queue.removeBaseAt(baseIndex);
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

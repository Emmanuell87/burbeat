import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/queue/widgets/queue_compact.dart';
import 'package:burbeat/features/queue/widgets/queue_fly_orchestrator.dart';
import 'package:burbeat/features/queue/widgets/queue_header_bar.dart';
import 'package:burbeat/features/queue/widgets/queue_next_from_section.dart';
import 'package:burbeat/features/queue/widgets/queue_now_playing_section.dart';
import 'package:burbeat/features/queue/widgets/queue_up_next_section.dart';

/// The queue side-panel.
///
/// Thin composition layer. Each section (Now Playing / Up Next / Next-from)
/// owns its own list state and animations via `animated_reorderable_list`. This
/// widget only:
///   - creates & provides the [QueueFlyOrchestrator],
///   - listens to the queue model to drive the overlay fly for the player's
///     Next / Previous buttons (taps within the list drive their own flies),
///   - lays out the header + scroll view.
class QueueView extends StatefulWidget {
  const QueueView({
    super.key,
    this.showClose = true,
    this.showHeader = true,
    this.scrollController,
    this.compact = false,
    this.showNowPlaying = true,
  });

  /// Whether the header shows the ✕ that closes the desktop's queue panel.
  final bool showClose;

  /// Whether it draws its own header ("Queue"). The phone's sheet draws it
  /// itself, as part of the handle that resizes the sheet.
  final bool showHeader;

  /// The list's scrolling (the phone's sheet passes its own, so scrolling
  /// the list also grows the sheet).
  final ScrollController? scrollController;

  /// Smaller rows and headers, for little height (see [QueueCompact]).
  final bool compact;

  /// Whether it lists the song playing; off where the player already
  /// shows it beside the queue.
  final bool showNowPlaying;

  @override
  State<QueueView> createState() => _QueueViewState();
}

class _QueueViewState extends State<QueueView> with TickerProviderStateMixin {
  late final QueueStateModel _queue;
  late final QueueFlyOrchestrator _fly;

  final GlobalKey _nowPlayingKey = GlobalKey();
  final GlobalKey<QueueUpNextSectionState> _upNextKey = GlobalKey();
  final GlobalKey<QueueNextFromSectionState> _nextFromKey = GlobalKey();

  Song? _prevCurrent;

  @override
  void initState() {
    super.initState();
    _queue = context.read<QueueStateModel>();
    _fly = QueueFlyOrchestrator(vsync: this);
    _prevCurrent = _queue.current;
    _queue.addListener(_onQueueChanged);
  }

  @override
  void dispose() {
    _queue.removeListener(_onQueueChanged);
    _fly.dispose();
    super.dispose();
  }

  // ── Queue listener: drive flies for Next / Previous buttons ────────────────

  void _onQueueChanged() {
    if (!mounted) return;
    final newCurrent = _queue.current;
    final oldCurrent = _prevCurrent;
    final intent = _queue.lastNavIntent;
    final currentChanged = !identical(newCurrent, _prevCurrent);
    _prevCurrent = newCurrent;

    if (!currentChanged || newCurrent == null) return;

    // Taps within the list mutate via playAt/playNowFromUpNext (intent == none)
    // and run their own fly; only the player transport buttons set an intent.
    if (intent == QueueNavIntent.next) {
      _flyForVirtualNext(newCurrent, oldCurrent);
    } else if (intent == QueueNavIntent.previous) {
      _flyForBack(newCurrent, oldCurrent);
    }
  }

  /// Player's Next button consumed the first Up Next / Next-from row. Fly that
  /// row's copy up to Now Playing while its real row collapses out.
  void _flyForVirtualNext(Song newCurrent, Song? oldCurrent) {
    int? slotId;
    Rect? source;
    bool fromUpNext = false;

    // Identity, not youtubeId: the consumed item IS the exact instance that
    // became `newCurrent` (next() does `_current = list.removeAt(0)`), so
    // `identical` pins the right row even with duplicates.
    final upFirst = _upNextKey.currentState?.firstSlot();
    if (upFirst != null && identical(upFirst.song, newCurrent)) {
      slotId = upFirst.id;
      source = _upNextKey.currentState?.firstItemRect();
      fromUpNext = true;
    } else {
      final nfqFirst = _nextFromKey.currentState?.firstSlot();
      if (nfqFirst != null && identical(nfqFirst.song, newCurrent)) {
        slotId = nfqFirst.id;
        source = _nextFromKey.currentState?.firstItemRect();
      }
    }

    final dest = _rectOf(_nowPlayingKey.currentContext);
    if (slotId == null || source == null || dest == null) return;

    _fly.forwardFly(
      flyingSong: newCurrent,
      flyingSlotId: slotId,
      source: source,
      dest: dest,
      oldCurrent: oldCurrent,
      overlayContext: context,
      showUpNextBadge: fromUpNext,
      // Model already advanced (this is the transport button) — no mutate.
    );
  }

  /// Player's Previous button pushed [oldCurrent] back to the top of Next-from.
  /// Fly it from Now Playing down into the freshly-inserted row.
  void _flyForBack(Song newCurrent, Song? oldCurrent) {
    if (oldCurrent == null) return;

    final off = (_queue.baseIndex + 1).clamp(0, _queue.baseActive.length);
    final tail = _queue.baseActive.sublist(off);
    // Identity, not youtubeId: only fly when the song that left NP is the exact
    // instance now sitting at the top of Next-from. A *different* B already at
    // the top (a duplicate) must NOT trigger a spurious fly.
    final landsInNfq = tail.isNotEmpty && identical(tail.first, oldCurrent);
    if (!landsInNfq) return;

    // Captured pre-rebuild: NP still shows oldCurrent; the NFQ first row is
    // still the OLD first row, i.e. exactly where the new row will land.
    final source = _rectOf(_nowPlayingKey.currentContext);
    if (source == null) return;
    final dest =
        _nextFromKey.currentState?.firstItemRect() ??
        source.translate(0, source.height + 8);

    _fly.prepareBackFly(oldCurrent: oldCurrent);
    final gen = _fly.backFlyGen;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _fly.backFlyGen != gen) return; // superseded by spam-back
      _fly.launchBackFly(
        flyingSong: oldCurrent,
        source: source,
        dest: dest,
        overlayContext: context,
      );
    });
  }

  Rect? _rectOf(BuildContext? ctx) {
    final box = ctx?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return null;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return null;
    return box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final queue = context.watch<QueueStateModel>();
    final current = queue.current;

    return ChangeNotifierProvider<QueueFlyOrchestrator>.value(
      value: _fly,
      child: Column(
        children: [
          if (widget.showHeader) QueueHeaderBar(showClose: widget.showClose),
          Expanded(
            child: QueueCompact(
              compact: widget.compact,
              child: CustomScrollView(
                controller: widget.scrollController,
                slivers: [
                  if (current != null && widget.showNowPlaying)
                    QueueNowPlayingSection(
                      npKey: _nowPlayingKey,
                      current: current,
                    ),
                  QueueUpNextSection(key: _upNextKey, npKey: _nowPlayingKey),
                  QueueNextFromSection(
                    key: _nextFromKey,
                    npKey: _nowPlayingKey,
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

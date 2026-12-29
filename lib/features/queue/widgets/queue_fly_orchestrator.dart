// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/queue/widgets/queue_item_tile.widget.dart';
import 'package:burbeat/features/queue/widgets/queue_now_playing_tile.dart';

/// Owns the overlay "fly" animation that moves a song card between a queue row
/// and the Now Playing slot (forward) or back the other way (back-button).
///
/// This is a plain [ChangeNotifier] (not a Widget) so it can be created once in
/// `_QueueViewState`, provided to the subtree, and listened to by the Now
/// Playing section (for its cross-fade) and the Next-from section (to hide the
/// consumed source row via [flyingSlotId]).
///
/// It does NOT decide *when* to fly nor capture rects — the view's queue-model
/// listener does that and calls [forwardFly] / [prepareBackFly] + [launchBackFly].
class QueueFlyOrchestrator extends ChangeNotifier {
  QueueFlyOrchestrator({required TickerProvider vsync}) : _vsync = vsync;

  final TickerProvider _vsync;

  /// Overlay travel duration. Kept ≥ the library's fixed ~300ms size-open so a
  /// back-fly's destination row finishes making room before the overlay lands.
  static const Duration kFly = Duration(milliseconds: 360);
  static const Duration _kLandingFade = Duration(milliseconds: 110);

  AnimationController? _flyCtrl;
  AnimationController? _landingFadeCtrl;
  OverlayEntry? _flyEntry;

  bool _isFlying = false;
  bool _isBackFly = false;
  bool _preLaunch = false;
  Song? _oldCurrentBeforeFly;
  bool _disposed = false;

  /// Slot ids currently being consumed by a forward fly. A SET (not a single
  /// id) so that rapid Next taps — which preempt one fly with the next — keep
  /// every consumed row hidden through its WHOLE exit animation. Otherwise a
  /// superseded fly's row reappears at its half-faded exit opacity.
  final Set<int> _consumedSlotIds = <int>{};

  /// The song a back-fly is taking to its row.
  Song? _landing;

  /// Whether [song]'s row waits for its copy to get there: only the copy is
  /// seen until then. By instance: another row may have the same song.
  bool isLanding(Song song) => identical(_landing, song);

  /// Bumped every time a back-fly is prepared or aborted. The view captures it
  /// after [prepareBackFly] and re-checks before [launchBackFly] so a stale
  /// post-frame launch from a superseded (spam) back is dropped.
  int _backFlyGen = 0;
  int get backFlyGen => _backFlyGen;

  // ── State for listeners ────────────────────────────────────────────────────

  /// Any fly (forward/back) currently scheduled or running.
  bool get isFlying => _isFlying;

  /// True for back-button flies (overlay leaves NP toward the queue).
  bool get isBackFly => _isBackFly;

  /// Back-fly only: true between scheduling and the post-frame overlay launch.
  /// During this window NP keeps the OLD song visible so it doesn't flash NEW.
  bool get preLaunch => _preLaunch;

  /// The pre-mutation current song — rendered in NP's "OLD" cross-fade layer.
  Song? get oldCurrentBeforeFly => _oldCurrentBeforeFly;

  /// True while [slotId]'s row is being consumed by a forward fly — the section
  /// renders it at `Opacity(0)` so only the overlay copy is visible. Stays true
  /// for the row's whole exit animation, even if a newer fly preempts this one.
  bool isSlotConsumed(int slotId) => _consumedSlotIds.contains(slotId);

  /// The 0→1 fly controller (or null when idle). Listen to it for per-tick
  /// repaint of the NP cross-fade.
  Animation<double>? get flyProgress => _flyCtrl;

  // ── Forward fly (tap a row, or virtual Next button) ────────────────────────

  /// Fly a copy of [flyingSong] from [source] (the tapped row) to [dest] (the
  /// Now Playing slot). [oldCurrent] is the pre-mutation current used for the
  /// NP cross-fade. [queueMutate] performs the actual queue change and is run
  /// synchronously after the overlay is in place; the source row is hidden
  /// reactively via [flyingSlotId] so it doesn't matter that it mutates now.
  void forwardFly({
    required Song flyingSong,
    int? flyingSlotId,
    required Rect source,
    required Rect dest,
    required Song? oldCurrent,
    required BuildContext overlayContext,
    bool showUpNextBadge = false,
    VoidCallback? queueMutate,
  }) {
    abort();
    _isFlying = true;
    _isBackFly = false;
    _preLaunch = false;
    _oldCurrentBeforeFly = oldCurrent;
    if (flyingSlotId != null) {
      _consumedSlotIds.add(flyingSlotId);
      final consumedId = flyingSlotId;
      // Keep the consumed row hidden for its full exit (content fade + size
      // collapse ≈ 750ms), independent of fly abort/arrival, then forget it.
      Future.delayed(kFly + const Duration(milliseconds: 350), () {
        if (_disposed) return;
        if (_consumedSlotIds.remove(consumedId)) notifyListeners();
      });
    }
    notifyListeners();

    _insertOverlay(
      flyingSong: flyingSong,
      source: source,
      dest: () => dest,
      overlayContext: overlayContext,
      showUpNextBadge: showUpNextBadge,
      useNowPlayingStyle: false,
      useLandingFade: false,
    );

    queueMutate?.call();
  }

  // ── Back fly (previous button): two-phase ──────────────────────────────────

  /// Phase 1, called synchronously from the model listener (before any
  /// rebuild). Marks a back-fly as pending so NP keeps showing [oldCurrent]
  /// for the frame before the overlay launches.
  void prepareBackFly({required Song oldCurrent}) {
    abort();
    _backFlyGen++;
    _isFlying = true;
    _isBackFly = true;
    _preLaunch = true;
    _oldCurrentBeforeFly = oldCurrent;
    _landing = oldCurrent;
    notifyListeners();
  }

  /// Phase 2, called in a post-frame callback once the destination row exists
  /// and its rect is known. If the back-fly was aborted meanwhile, no-op.
  /// [dest] is asked on the way: the row moves while its section opens.
  void launchBackFly({
    required Song flyingSong,
    required Rect source,
    required Rect Function() dest,
    required BuildContext overlayContext,
  }) {
    // Only launch the still-pending back-fly (not yet launched, no overlay up).
    if (!_isFlying || !_isBackFly || !_preLaunch || _flyEntry != null) return;
    _preLaunch = false;
    notifyListeners();

    _insertOverlay(
      flyingSong: flyingSong,
      source: source,
      dest: dest,
      overlayContext: overlayContext,
      showUpNextBadge: false,
      useNowPlayingStyle: false,
      useLandingFade: true,
    );
  }

  // ── Internal ───────────────────────────────────────────────────────────────

  void _insertOverlay({
    required Song flyingSong,
    required Rect source,
    required Rect Function() dest,
    required BuildContext overlayContext,
    required bool showUpNextBadge,
    required bool useNowPlayingStyle,
    required bool useLandingFade,
  }) {
    final ctrl = AnimationController(vsync: _vsync, duration: kFly);
    _flyCtrl = ctrl;

    final way = CurvedAnimation(parent: ctrl, curve: Curves.easeInOutCubic);
    // Forward flies fade the overlay out over the last 30% (cross-fade with the
    // NP Stack). Back flies stay opaque through the fly and use a post-landing
    // fade instead, on top of the freshly inserted row.
    final fadeAnim = useLandingFade
        ? const AlwaysStoppedAnimation<double>(1.0)
        : Tween<double>(begin: 1.0, end: 0.0).animate(
            CurvedAnimation(
              parent: ctrl,
              curve: const Interval(0.70, 1.0, curve: Curves.easeIn),
            ),
          );

    final entry = OverlayEntry(
      builder: (_) {
        final landing = _landingFadeCtrl;
        return AnimatedBuilder(
          animation: landing == null ? ctrl : Listenable.merge([ctrl, landing]),
          builder: (_, _) {
            final rect = Rect.lerp(source, dest(), way.value);
            if (rect == null) return const SizedBox.shrink();
            final opacity = landing?.value ?? fadeAnim.value;
            final inner = useNowPlayingStyle
                ? NowPlayingTile(song: flyingSong, inset: false)
                : QueueItemTile(
                    song: flyingSong,
                    isCurrent: false,
                    showUpNextBadge: showUpNextBadge,
                    inset: false,
                  );
            return Positioned.fromRect(
              rect: rect,
              child: IgnorePointer(
                child: Opacity(
                  opacity: opacity,
                  // Same inset and corners as the rows, so the shadow
                  // follows the rounded row instead of the full-width slot.
                  child: Padding(
                    padding: QueueItemTile.rowInset,
                    child: Material(
                      color: Colors.transparent,
                      elevation: 6,
                      borderRadius: BorderRadius.circular(8),
                      clipBehavior: Clip.antiAlias,
                      child: inner,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    _flyEntry = entry;
    Overlay.of(overlayContext).insert(entry);

    ctrl.forward().then((_) {
      // Aborted / superseded by a newer fly → that path already cleaned up.
      if (!identical(_flyCtrl, ctrl)) return;
      _onFlyArrived(ctrl, entry, useLandingFade: useLandingFade);
    });
  }

  void _onFlyArrived(
    AnimationController ctrl,
    OverlayEntry entry, {
    required bool useLandingFade,
  }) {
    // Clear the cross-fade state so the list and NP settle to their final
    // render. The overlay survives a bit longer to mask the hand-off (below).
    // NOTE: we do NOT clear _consumedSlotIds here — the consumed row's exit
    // animation is still running and its own timer un-hides it later.
    _isFlying = false;
    _isBackFly = false;
    _preLaunch = false;
    _oldCurrentBeforeFly = null;
    _landing = null;
    _flyCtrl = null;
    notifyListeners();

    if (useLandingFade) {
      // Cross-fade the overlay out over the freshly-settled row. Masks any
      // sub-pixel mismatch / 1-frame layout latency from the native insert.
      final landing = AnimationController(
        vsync: _vsync,
        duration: _kLandingFade,
        value: 1.0,
      );
      _landingFadeCtrl = landing;
      entry.markNeedsBuild();
      landing.reverse().whenComplete(() {
        entry.remove();
        if (identical(_flyEntry, entry)) _flyEntry = null;
        if (identical(_landingFadeCtrl, landing)) _landingFadeCtrl = null;
        landing.dispose();
        ctrl.dispose();
      });
    } else {
      // Forward: overlay already at opacity 0 from fadeAnim. Keep it one extra
      // frame so the underneath row finishes its mount + paint, then drop it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          // Not if a newer fly (or closing the queue) already dropped it.
          if (identical(_flyEntry, entry)) {
            entry.remove();
            _flyEntry = null;
          }
          ctrl.dispose();
        });
      });
    }
  }

  /// Cancel any in-flight fly and reset all visual state immediately.
  void abort() {
    final hadState =
        _isFlying ||
        _flyCtrl != null ||
        _flyEntry != null ||
        _landingFadeCtrl != null;
    _flyCtrl?.stop();
    _flyCtrl?.dispose();
    _flyCtrl = null;
    _landingFadeCtrl?.stop();
    _landingFadeCtrl?.dispose();
    _landingFadeCtrl = null;
    _flyEntry?.remove();
    _flyEntry = null;
    _isFlying = false;
    _isBackFly = false;
    _preLaunch = false;
    _oldCurrentBeforeFly = null;
    _landing = null;
    // _consumedSlotIds intentionally untouched: a preempted fly's row must stay
    // hidden through its exit (its own timer cleans it up).
    if (hadState) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _flyCtrl?.dispose();
    _flyCtrl = null;
    _landingFadeCtrl?.dispose();
    _landingFadeCtrl = null;
    _flyEntry?.remove();
    _flyEntry = null;
    super.dispose();
  }
}

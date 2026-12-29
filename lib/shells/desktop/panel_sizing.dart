// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

/// Sizes of the side panels and the rules for dragging them.
/// Pure (no widgets) so the rules are unit tested.
abstract final class PanelSizing {
  // ── Sidebar: two fixed states, no free width ─────────────────────────────
  static const double sidebarCollapsed = 68;
  static const double sidebarExpandedWidth = 150;

  /// Dragging the sidebar edge past this width expands it; below, it
  /// collapses (halfway between both states).
  static const double sidebarSnapAt =
      (sidebarCollapsed + sidebarExpandedWidth) / 2;

  // ── Queue ────────────────────────────────────────────────────────────────
  static const double queueDefault = 320;
  static const double queueMin = 250;
  static const double queueMax = 360;

  /// Below this much room to move, the queue can't be resized at all: a
  /// handle that only moves a few px feels broken, not adjustable.
  static const double queueMinResizeRange = 40;

  /// The main content never gets narrower than this because of the side
  /// panels. Chosen so the minimum window (720) fits exactly: 32 of gaps
  /// (window margins + resize handles) + 68 collapsed sidebar + 360
  /// content + 260 queue.
  static const double contentMin = 360;

  /// Space around and between the panels (they are cards on the window
  /// background). The resize handles live in these gaps.
  static const double gap = 8;

  /// Corner radius of the panel cards (sidebar, content, queue).
  static const double cardRadius = 10;

  /// Whether the sidebar is expanded for a raw dragged width
  /// (pointer-following, unclamped): it snaps to the nearest state.
  static bool sidebarFromDrag(double rawWidth) => rawWidth >= sidebarSnapAt;

  /// Largest queue width that still leaves [contentMin] for the content.
  /// [fixedWidth] is everything else in the row (resize handles): leaving it
  /// out would let the drag take room the sidebar needs and collapse it.
  static double queueMaxFor({
    required double windowWidth,
    required double sidebarWidth,
    double fixedWidth = 0,
  }) {
    final room = windowWidth - fixedWidth - sidebarWidth - contentMin;
    return math.max(queueMin, math.min(queueMax, room));
  }

  /// Whether the queue has enough room to move ([queueMinResizeRange]) to be
  /// resizable at all. Same inputs as [queueMaxFor].
  static bool queueCanResize({
    required double windowWidth,
    required double sidebarWidth,
    double fixedWidth = 0,
  }) =>
      queueMaxFor(
            windowWidth: windowWidth,
            sidebarWidth: sidebarWidth,
            fixedWidth: fixedWidth,
          ) -
          queueMin >=
      queueMinResizeRange;

  /// Queue width for a raw dragged width, within limits.
  static double queueFromDrag(
    double rawWidth, {
    required double windowWidth,
    required double sidebarWidth,
    double fixedWidth = 0,
  }) => rawWidth
      .clamp(
        queueMin,
        queueMaxFor(
          windowWidth: windowWidth,
          sidebarWidth: sidebarWidth,
          fixedWidth: fixedWidth,
        ),
      )
      .toDouble();

  /// Widths actually shown for the current window, resolving both panels
  /// together (the user's saved choices are inputs and are never changed):
  ///
  /// 1. the content keeps at least [contentMin];
  /// 2. a visible queue keeps at least [queueMin];
  /// 3. the sidebar gives way first: if its expanded width doesn't fit, it
  ///    shows collapsed ([sidebarAutoCollapsed]).
  ///
  /// [fixedWidth] is everything else in the row (resize handles).
  static ({
    double sidebarWidth,
    bool sidebarExpanded,
    bool sidebarAutoCollapsed,
    double queueWidth,
  })
  resolve({
    required double windowWidth,
    required bool sidebarExpanded,
    required bool queueVisible,
    required double queueWidth,
    double fixedWidth = 0,
  }) {
    final available = windowWidth - fixedWidth;
    final queue = queueVisible
        ? queueWidth.clamp(queueMin, queueMax).toDouble()
        : 0.0;

    var expanded = sidebarExpanded;
    var autoCollapsed = false;
    var sidebar = sidebarCollapsed;
    if (sidebarExpanded) {
      final room = available - queue - contentMin;
      if (room >= sidebarExpandedWidth) {
        sidebar = sidebarExpandedWidth;
      } else {
        expanded = false;
        autoCollapsed = true;
      }
    }

    final queueShown = queueVisible
        ? queue
              .clamp(
                queueMin,
                math.max(queueMin, available - sidebar - contentMin),
              )
              .toDouble()
        : 0.0;

    return (
      sidebarWidth: sidebar,
      sidebarExpanded: expanded,
      sidebarAutoCollapsed: autoCollapsed,
      queueWidth: queueShown,
    );
  }
}

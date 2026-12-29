// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/foundation.dart';

import '../../core/database/settings_service.dart';
import '../../features/queue/state/queue_panel.model.dart';
import '../../features/queue/widgets/queue_peek_tab.widget.dart';
import 'panel_sizing.dart';
import 'resize_handle.dart';

/// Sizes of the desktop side panels: the sidebar (expanded or collapsed)
/// and the queue's width, as the user left them (saved in the settings),
/// and dragging their edges.
///
/// [resolve] fits them to a window so the content always keeps its
/// minimum: a narrow window may show the sidebar collapsed without
/// changing the saved choice. See [PanelSizing] for the rules.
///
/// With nothing loaded in the player ([hasTrack] false) there is no queue
/// to show: neither the queue nor its peek tab take room.
class DesktopPanels extends ChangeNotifier {
  DesktopPanels(this._settings, this._queue, {bool Function()? hasTrack})
    : _hasTrack = hasTrack ?? _always,
      _sidebarExpanded = _settings.sidebarExpanded ?? true,
      _queueWidth = (_settings.queueWidth ?? PanelSizing.queueDefault)
          .clamp(PanelSizing.queueMin, PanelSizing.queueMax)
          .toDouble();

  final SettingsService _settings;
  final QueuePanelModel _queue;
  final bool Function() _hasTrack;

  static bool _always() => true;

  /// Whether the queue is on screen: open, with something in the player.
  bool get showsQueue => _queue.visible && _hasTrack();

  /// Whether the closed queue's peek tab is on screen.
  bool get showsPeek => !_queue.visible && _hasTrack();

  bool _sidebarExpanded;
  double _queueWidth;
  double _dragRaw = 0; // pointer-following width during a drag

  /// Width the closed queue's peek tab previews it at.
  double get peekWidth =>
      _queueWidth.clamp(PanelSizing.queueMin, PanelSizing.queueMax).toDouble();

  /// Width of everything in the panels row that isn't the sidebar, the
  /// content or the queue: window margins, resize handles and the peek tab.
  static double fixedWidthFor({
    required bool queueVisible,
    required bool peek,
  }) =>
      2 * PanelSizing.gap +
      ResizeHandle.hitWidth +
      (queueVisible ? ResizeHandle.hitWidth : 0) +
      (peek ? PanelSizing.gap + QueuePeekTab.restWidth : 0);

  /// Panel widths actually shown in a window [windowWidth] wide.
  ({
    double sidebarWidth,
    bool sidebarExpanded,
    bool sidebarAutoCollapsed,
    double queueWidth,
  })
  resolve(double windowWidth) => PanelSizing.resolve(
    windowWidth: windowWidth,
    sidebarExpanded: _sidebarExpanded,
    queueVisible: showsQueue,
    queueWidth: _queueWidth,
    fixedWidth: fixedWidthFor(queueVisible: showsQueue, peek: showsPeek),
  );

  /// Whether the queue's edge may be dragged (locked when it could only
  /// move a few px).
  bool queueCanResize(double windowWidth) => PanelSizing.queueCanResize(
    windowWidth: windowWidth,
    sidebarWidth: resolve(windowWidth).sidebarWidth,
    fixedWidth: fixedWidthFor(queueVisible: true, peek: false),
  );

  /// Saves the sizes (after a drag ends, or a toggle/reset).
  void save() {
    _settings.setSidebarExpanded(_sidebarExpanded);
    _settings.setQueueWidth(_queueWidth);
  }

  // ── Sidebar ──────────────────────────────────────────────────────────────

  /// The sidebar's toggle: the other state than the one shown, making room
  /// if needed.
  void toggleSidebar(double windowWidth) {
    _setSidebar(!resolve(windowWidth).sidebarExpanded, windowWidth);
    save();
  }

  /// Double-click on its edge: back to expanded.
  void resetSidebar(double windowWidth) {
    _setSidebar(true, windowWidth);
    save();
  }

  void startSidebarDrag(double windowWidth) {
    _dragRaw = resolve(windowWidth).sidebarWidth;
  }

  /// The edge follows the pointer only to pick a state: the sidebar snaps
  /// (animated) to collapsed or expanded as the pointer crosses halfway.
  void dragSidebar(double dx, double windowWidth) {
    _dragRaw += dx;
    final expanded = PanelSizing.sidebarFromDrag(_dragRaw);
    // Compared with what is shown: dragging out a sidebar collapsed for lack
    // of room must still make room for it.
    if (expanded == resolve(windowWidth).sidebarExpanded) return;
    _setSidebar(expanded, windowWidth);
  }

  void _setSidebar(bool expanded, double windowWidth) {
    _sidebarExpanded = expanded;
    notifyListeners();
    // The reverse of opening the queue collapsing the sidebar: expanding
    // the sidebar when the queue leaves no room for it closes the queue
    // (its peek tab stays to bring it back).
    if (resolve(windowWidth).sidebarAutoCollapsed) _queue.hide();
  }

  // ── Queue ────────────────────────────────────────────────────────────────

  void startQueueDrag() {
    _dragRaw = _queueWidth;
  }

  void dragQueue(double dx, double windowWidth) {
    _dragRaw -= dx; // the handle is on the queue's left edge
    _queueWidth = PanelSizing.queueFromDrag(
      _dragRaw,
      windowWidth: windowWidth,
      sidebarWidth: resolve(windowWidth).sidebarWidth,
      fixedWidth: fixedWidthFor(queueVisible: true, peek: false),
    );
    notifyListeners();
  }

  /// Double-click on its edge: back to the default width.
  void resetQueue() {
    _queueWidth = PanelSizing.queueDefault;
    notifyListeners();
    save();
  }
}

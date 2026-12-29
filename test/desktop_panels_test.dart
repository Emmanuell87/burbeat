// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/features/queue/state/queue_panel.model.dart';
import 'package:burbeat/shells/desktop/desktop_panels.dart';
import 'package:burbeat/shells/desktop/panel_sizing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const wide = 1600.0;
  const narrow = 720.0; // the minimum window

  late Database db;
  late SettingsService settings;
  late QueuePanelModel queue;
  late DesktopPanels panels;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    settings = await SettingsService.open(db);
    queue = QueuePanelModel();
    panels = DesktopPanels(settings, queue);
  });

  tearDown(() async {
    // Toggles and resets save without being awaited: let them finish.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await db.close();
  });

  /// Lets the settings writes finish.
  Future<void> saved() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  test('starts expanded with the default queue width', () {
    final layout = panels.resolve(wide);
    expect(layout.sidebarExpanded, isTrue);
    expect(layout.sidebarWidth, PanelSizing.sidebarExpandedWidth);
    expect(panels.peekWidth, PanelSizing.queueDefault);
  });

  test('the toggle flips the sidebar, notifies and is saved', () async {
    var notified = 0;
    panels.addListener(() => notified++);
    panels.toggleSidebar(wide);
    expect(panels.resolve(wide).sidebarExpanded, isFalse);
    expect(notified, 1);
    await saved();
    expect(settings.sidebarExpanded, isFalse);
    expect(
      DesktopPanels(settings, queue).resolve(wide).sidebarExpanded,
      isFalse,
    );
  });

  test('dragging the sidebar edge snaps at halfway', () {
    panels.startSidebarDrag(wide);
    panels.dragSidebar(-20, wide); // still past halfway
    expect(panels.resolve(wide).sidebarExpanded, isTrue);
    panels.dragSidebar(-60, wide);
    expect(panels.resolve(wide).sidebarExpanded, isFalse);
  });

  test(
    'expanding the sidebar where the open queue leaves no room closes it',
    () {
      panels.toggleSidebar(narrow); // collapse
      queue.show();
      panels.toggleSidebar(narrow); // expand: no room with the queue open
      expect(queue.visible, isFalse);
      expect(panels.resolve(narrow).sidebarExpanded, isTrue);
    },
  );

  test('the queue drags within its limits; double-click resets it', () {
    queue.show();
    panels.startQueueDrag();
    panels.dragQueue(-500, wide); // the handle is on its left edge
    expect(panels.resolve(wide).queueWidth, PanelSizing.queueMax);
    panels.dragQueue(1000, wide);
    expect(panels.resolve(wide).queueWidth, PanelSizing.queueMin);
    panels.resetQueue();
    expect(panels.resolve(wide).queueWidth, PanelSizing.queueDefault);
  });

  test('with nothing in the player there is no queue nor peek tab', () {
    var hasTrack = false;
    final p = DesktopPanels(settings, queue, hasTrack: () => hasTrack);
    queue.show();
    expect(p.showsQueue, isFalse);
    expect(p.showsPeek, isFalse);
    // The room they'd take goes to the content: at the minimum window the
    // open sidebar fits, as with neither of them.
    expect(p.resolve(narrow).sidebarExpanded, isTrue);
    expect(p.resolve(narrow).sidebarAutoCollapsed, isFalse);

    hasTrack = true;
    expect(p.showsQueue, isTrue);
    queue.hide();
    expect(p.showsPeek, isTrue);
  });

  test('a saved queue width comes back', () async {
    await settings.setQueueWidth(300);
    expect(DesktopPanels(settings, queue).peekWidth, 300);
  });
}

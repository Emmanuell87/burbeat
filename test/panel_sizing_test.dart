// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/shells/desktop/panel_sizing.dart';
import 'package:burbeat/shells/desktop/resize_handle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PanelSizing.sidebarFromDrag', () {
    test('snaps to the nearest of the two states', () {
      expect(
        PanelSizing.sidebarFromDrag(PanelSizing.sidebarCollapsed),
        isFalse,
      );
      expect(
        PanelSizing.sidebarFromDrag(PanelSizing.sidebarSnapAt - 1),
        isFalse,
      );
      expect(PanelSizing.sidebarFromDrag(PanelSizing.sidebarSnapAt), isTrue);
      expect(PanelSizing.sidebarFromDrag(1000), isTrue);
      expect(PanelSizing.sidebarFromDrag(-50), isFalse);
    });
  });

  group('PanelSizing queue', () {
    test('stays within its own limits on a wide window', () {
      double q(double raw) =>
          PanelSizing.queueFromDrag(raw, windowWidth: 2000, sidebarWidth: 200);
      expect(q(100), PanelSizing.queueMin);
      expect(q(350), 350);
      expect(q(900), PanelSizing.queueMax);
    });

    test('never squeezes the content below its minimum', () {
      // 950 - 32 gaps - 200 sidebar - 360 content = 358 for the queue.
      expect(
        PanelSizing.queueFromDrag(
          480,
          windowWidth: 950,
          sidebarWidth: 200,
          fixedWidth: 32,
        ),
        358,
      );
    });

    test('dragging to the limit never collapses an open sidebar', () {
      for (final window in [912.0, 950.0, 980.0, 1000.0, 1100.0]) {
        final queue = PanelSizing.queueFromDrag(
          9999,
          windowWidth: window,
          sidebarWidth: PanelSizing.sidebarExpandedWidth,
          fixedWidth: 32,
        );
        final r = PanelSizing.resolve(
          windowWidth: window,
          sidebarExpanded: true,
          queueVisible: true,
          queueWidth: queue,
          fixedWidth: 32,
        );
        expect(r.sidebarExpanded, isTrue, reason: 'at $window');
        expect(r.queueWidth, queue, reason: 'at $window');
      }
    });

    test('a tiny window still gets the minimum queue', () {
      expect(
        PanelSizing.queueMaxFor(windowWidth: 700, sidebarWidth: 200),
        PanelSizing.queueMin,
      );
    });
  });

  group('PanelSizing.queueCanResize', () {
    bool can(double window, double sidebar) => PanelSizing.queueCanResize(
      windowWidth: window,
      sidebarWidth: sidebar,
      fixedWidth: 32,
    );

    test('locked at the minimum window', () {
      expect(can(720, PanelSizing.sidebarCollapsed), isFalse);
    });

    test('unlocks once it can move at least 40px', () {
      // Collapsed sidebar: 750 - 32 - 68 - 360 = 290 = 250 + 40.
      expect(can(749, PanelSizing.sidebarCollapsed), isFalse);
      expect(can(750, PanelSizing.sidebarCollapsed), isTrue);
      // Open sidebar: 832 - 32 - 150 - 360 = 290.
      expect(can(831, PanelSizing.sidebarExpandedWidth), isFalse);
      expect(can(832, PanelSizing.sidebarExpandedWidth), isTrue);
    });
  });

  group('PanelSizing.resolve', () {
    // Window margins (2 x 8) + two resize handles (2 x 8) with the queue open.
    const handles = 32.0;

    test('a wide window shows the saved widths untouched', () {
      final r = PanelSizing.resolve(
        windowWidth: 1920,
        sidebarExpanded: true,
        queueVisible: true,
        queueWidth: 340,
        fixedWidth: handles,
      );
      expect(r.sidebarExpanded, isTrue);
      expect(r.sidebarAutoCollapsed, isFalse);
      expect(r.sidebarWidth, PanelSizing.sidebarExpandedWidth);
      expect(r.queueWidth, 340);
    });

    test('expands only when its full width fits', () {
      // 862 - 32 - 320 queue - 360 content = exactly 150.
      for (final (width, fits) in [(862.0, true), (861.0, false)]) {
        final r = PanelSizing.resolve(
          windowWidth: width,
          sidebarExpanded: true,
          queueVisible: true,
          queueWidth: 320,
          fixedWidth: handles,
        );
        expect(r.sidebarExpanded, fits, reason: 'at $width');
        expect(r.sidebarAutoCollapsed, !fits, reason: 'at $width');
        expect(
          r.sidebarWidth,
          fits
              ? PanelSizing.sidebarExpandedWidth
              : PanelSizing.sidebarCollapsed,
        );
      }
    });

    test('collapses temporarily when not even its minimum fits', () {
      // 860 - 32 - 320 - 360 = 148 < 150.
      final r = PanelSizing.resolve(
        windowWidth: 860,
        sidebarExpanded: true,
        queueVisible: true,
        queueWidth: 320,
        fixedWidth: handles,
      );
      expect(r.sidebarExpanded, isFalse);
      expect(r.sidebarAutoCollapsed, isTrue);
      expect(r.sidebarWidth, PanelSizing.sidebarCollapsed);
      expect(r.queueWidth, 320);
    });

    test('at the minimum window the queue is 260 and the content fits', () {
      final r = PanelSizing.resolve(
        windowWidth: 720,
        sidebarExpanded: true,
        queueVisible: true,
        queueWidth: 480,
        fixedWidth: handles,
      );
      expect(r.sidebarAutoCollapsed, isTrue);
      // 720 - 32 gaps - 68 collapsed sidebar - 360 content = 260.
      expect(r.queueWidth, 260);
    });

    test('at the minimum window without queue the sidebar stays open', () {
      final r = PanelSizing.resolve(
        windowWidth: 720,
        sidebarExpanded: true,
        queueVisible: false,
        queueWidth: 320,
        fixedWidth: 24,
      );
      expect(r.sidebarExpanded, isTrue);
      expect(r.queueWidth, 0);
      expect(r.sidebarWidth, PanelSizing.sidebarExpandedWidth);
    });

    test('a sidebar the user collapsed is not reported as auto-collapsed', () {
      final r = PanelSizing.resolve(
        windowWidth: 720,
        sidebarExpanded: false,
        queueVisible: true,
        queueWidth: 320,
        fixedWidth: handles,
      );
      expect(r.sidebarExpanded, isFalse);
      expect(r.sidebarAutoCollapsed, isFalse);
    });
  });

  group('ResizeHandle', () {
    testWidgets('a disabled handle ignores drags and double-clicks', (t) async {
      var started = 0, resets = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                height: 300,
                child: ResizeHandle(
                  enabled: false,
                  onDragStart: () => started++,
                  onDrag: (_) => started++,
                  onReset: () => resets++,
                  activeColor: Colors.green,
                ),
              ),
            ),
          ),
        ),
      );
      await t.drag(find.byType(ResizeHandle), const Offset(60, 0));
      await t.tap(find.byType(ResizeHandle));
      await t.pump(const Duration(milliseconds: 50));
      await t.tap(find.byType(ResizeHandle));
      await t.pumpAndSettle();
      expect(started, 0);
      expect(resets, 0);
    });

    testWidgets('reports drag deltas and double-click resets', (t) async {
      final deltas = <double>[];
      var started = 0, ended = 0, resets = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                height: 300,
                child: ResizeHandle(
                  onDragStart: () => started++,
                  onDrag: deltas.add,
                  onDragEnd: () => ended++,
                  onReset: () => resets++,
                  activeColor: Colors.green,
                ),
              ),
            ),
          ),
        ),
      );

      await t.drag(find.byType(ResizeHandle), const Offset(60, 0));
      await t.pumpAndSettle();
      expect(started, 1);
      expect(ended, 1);
      expect(deltas.fold<double>(0, (a, b) => a + b), closeTo(60, 0.5));

      await t.tap(find.byType(ResizeHandle));
      await t.pump(const Duration(milliseconds: 50));
      await t.tap(find.byType(ResizeHandle));
      await t.pumpAndSettle();
      expect(resets, 1);
    });
  });
}

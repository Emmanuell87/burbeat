// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Drag-to-reorder in the queue panel, using the same list widget and row tile
// as the Up Next / Next-from sections.

import 'package:animated_reorderable_list/animated_reorderable_list.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/queue/widgets/queue_item_tile.widget.dart';
import 'package:burbeat/features/queue/widgets/queue_slot.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class _Harness extends StatefulWidget {
  const _Harness({
    required this.onReorder,
    required this.onTap,
    required this.onSwiped,
    required this.onRemove,
  });

  final void Function(int from, int to) onReorder;
  final void Function(int index) onTap;
  final void Function(String id) onSwiped;
  final void Function(int index) onRemove;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  List<Song> songs = [
    for (final id in ['song_00', 'song_01', 'song_02', 'song_03', 'song_04'])
      Song(
        youtubeId: id,
        title: 'Title $id',
        author: 'Artist',
        filePath: 'C:/none/$id.m4a',
      ),
  ];

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // The app's theme: the long-press menu uses its colors. It's built
      // once, so it would keep the first test's platform: set this one's.
      theme: AppTheme.theme.copyWith(platform: defaultTargetPlatform),
      home: Scaffold(
        body: SizedBox(
          width: 320,
          child: CustomScrollView(
            slivers: [
              ReorderableAnimatedListImpl<Song>(
                items: songs,
                scrollDirection: Axis.vertical,
                isSameItem: (a, b) => a.youtubeId == b.youtubeId,
                buildDefaultDragHandles: false,
                // As the queue sections: a long press is the row's menu.
                dragStartDelay: const Duration(seconds: 1),
                proxyDecorator: queueDragProxy,
                onReorder: (oldIndex, newIndex) {
                  newIndex = queueDropIndex(newIndex, songs.length);
                  setState(
                    () => songs.insert(newIndex, songs.removeAt(oldIndex)),
                  );
                  widget.onReorder(oldIndex, newIndex);
                },
                itemBuilder: (ctx, index) => KeyedSubtree(
                  key: ValueKey(songs[index].youtubeId),
                  child: QueueItemTile(
                    song: songs[index],
                    isCurrent: false,
                    reorderIndex: index,
                    onTap: () => widget.onTap(index),
                    onRemove: () => widget.onRemove(index),
                    onSwipedAway: () {
                      final song = songs[index];
                      setState(() => songs.removeAt(index));
                      widget.onSwiped(song.youtubeId);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void main() {
  final desktop = TargetPlatformVariant.only(TargetPlatform.windows);
  final mobile = TargetPlatformVariant.only(TargetPlatform.android);
  late List<(int, int)> reorders;
  late List<int> taps;
  late List<String> swiped;
  late List<int> removed;

  Future<void> pumpHarness(WidgetTester tester) async {
    reorders = [];
    taps = [];
    swiped = [];
    removed = [];
    await tester.pumpWidget(
      _Harness(
        onReorder: (f, t) => reorders.add((f, t)),
        onTap: taps.add,
        onSwiped: swiped.add,
        onRemove: removed.add,
      ),
    );
    // Let the list's own entry animations (timers) finish: rows no longer
    // splash on a tap, so nothing else would keep time running.
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Presses on [start], optionally holds, moves down by [dy] in small steps
  /// (like a real pointer), then releases.
  Future<void> drag(
    WidgetTester tester,
    Offset start,
    double dy, {
    required PointerDeviceKind kind,
    Duration hold = Duration.zero,
  }) async {
    final g = await tester.startGesture(start, kind: kind);
    if (hold > Duration.zero) await tester.pump(hold);
    for (var i = 0; i < 10; i++) {
      await g.moveBy(Offset(0, dy / 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
  }

  Offset titleOf(WidgetTester tester, String id) =>
      tester.getCenter(find.text('Title $id'));

  group('desktop (mouse)', () {
    testWidgets('click-and-drag on the text reorders immediately', (
      tester,
    ) async {
      await pumpHarness(tester);
      final rowH = tester.getSize(find.byType(QueueItemTile).first).height;

      await drag(
        tester,
        titleOf(tester, 'song_00'),
        rowH * 2.5,
        kind: PointerDeviceKind.mouse,
      );

      expect(reorders, isNotEmpty, reason: 'no reorder without holding');
      expect(reorders.single.$1, 0);
      expect(reorders.single.$2, greaterThanOrEqualTo(2));
    }, variant: desktop);

    testWidgets('click-and-drag on the artwork or the blank after the '
        'title reorders too', (tester) async {
      await pumpHarness(tester);
      final row = tester.getRect(find.byType(QueueItemTile).first);
      final rowH = row.height;

      await drag(
        tester,
        Offset(row.left + 30, row.center.dy),
        rowH * 2.5,
        kind: PointerDeviceKind.mouse,
      );
      expect(reorders, hasLength(1));
      expect(reorders.single.$1, 0);

      reorders.clear();
      final blank = tester.getRect(find.byType(QueueItemTile).first);
      await drag(
        tester,
        Offset(blank.right - 80, blank.center.dy),
        rowH * 2.5,
        kind: PointerDeviceKind.mouse,
      );
      expect(reorders, hasLength(1));
    }, variant: desktop);

    testWidgets('clicking the artwork plays (no drag)', (tester) async {
      await pumpHarness(tester);
      final row = tester.getRect(find.byType(QueueItemTile).at(1));
      await tester.tapAt(
        Offset(row.left + 30, row.center.dy),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();

      expect(taps, [1]);
      expect(reorders, isEmpty);
    }, variant: desktop);

    testWidgets('clicking the text plays, without reordering', (tester) async {
      await pumpHarness(tester);
      await tester.tapAt(
        titleOf(tester, 'song_02'),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(taps, [2]);
      expect(reorders, isEmpty);
    }, variant: desktop);
  });

  group('mobile (touch)', () {
    testWidgets('tapping the title plays the row', (tester) async {
      await pumpHarness(tester);
      await tester.tapAt(titleOf(tester, 'song_02'));
      await tester.pumpAndSettle();
      expect(taps, [2]);
      expect(reorders, isEmpty);
    }, variant: mobile);

    testWidgets('dragging the handle reorders right away', (tester) async {
      await pumpHarness(tester);
      final rowH = tester.getSize(find.byType(QueueItemTile).first).height;
      final handle = tester.getCenter(find.byIcon(LucideIcons.equal).first);

      await drag(tester, handle, rowH * 2.5, kind: PointerDeviceKind.touch);

      expect(reorders, isNotEmpty);
      expect(reorders.single.$1, 0);
    }, variant: mobile);

    testWidgets('dropped on the last row, it goes last', (tester) async {
      await pumpHarness(tester);
      final rowH = tester.getSize(find.byType(QueueItemTile).first).height;
      final handle = tester.getCenter(find.byIcon(LucideIcons.equal).first);

      await drag(tester, handle, rowH * 4, kind: PointerDeviceKind.touch);

      expect(reorders, [(0, 4)]);
      final titles = [
        for (final t in tester.widgetList<QueueItemTile>(
          find.byType(QueueItemTile),
        ))
          t.song.youtubeId,
      ];
      expect(titles.last, 'song_00');
    }, variant: mobile);

    testWidgets('dropped on the next row, it moves one down', (tester) async {
      await pumpHarness(tester);
      final rowH = tester.getSize(find.byType(QueueItemTile).first).height;
      final handle = tester.getCenter(find.byIcon(LucideIcons.equal).first);

      await drag(tester, handle, rowH, kind: PointerDeviceKind.touch);

      expect(reorders, [(0, 1)]);
    }, variant: mobile);

    testWidgets('the whole right end drags, not just the icon', (tester) async {
      await pumpHarness(tester);
      final row = tester.getRect(find.byType(QueueItemTile).first);
      // Near the row's top-right corner, away from the icon.
      final corner = Offset(row.right - 14, row.top + 8);

      await drag(
        tester,
        corner,
        row.height * 2.5,
        kind: PointerDeviceKind.touch,
      );

      expect(reorders, isNotEmpty);
      expect(taps, isEmpty);
    }, variant: mobile);

    testWidgets('swiping a row left removes it', (tester) async {
      await pumpHarness(tester);
      // In steps, like a finger (a single jump is mostly eaten by the slop).
      await tester.timedDrag(
        find.text('Title song_01'),
        const Offset(-250, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();

      expect(swiped, ['song_01']);
      expect(find.text('Title song_01'), findsNothing);
      expect(taps, isEmpty);
    }, variant: mobile);

    testWidgets('a long press opens the menu, not a reorder', (tester) async {
      await pumpHarness(tester);
      final rowH = tester.getSize(find.byType(QueueItemTile).first).height;

      await drag(
        tester,
        titleOf(tester, 'song_00'),
        rowH * 2.5,
        kind: PointerDeviceKind.touch,
        hold: const Duration(milliseconds: 700),
      );

      expect(reorders, isEmpty);
      expect(find.text('Remove from queue'), findsOneWidget);
    }, variant: mobile);

    testWidgets('the menu removes the song', (tester) async {
      await pumpHarness(tester);
      await tester.longPress(find.text('Title song_03'));
      await tester.pumpAndSettle();

      expect(find.text('Add to playlist'), findsOneWidget);
      await tester.tap(find.text('Remove from queue'));
      await tester.pumpAndSettle();

      expect(removed, [3]);
      expect(find.text('Remove from queue'), findsNothing); // sheet closed
      expect(taps, isEmpty);
    }, variant: mobile);

    testWidgets('a quick touch swipe does not reorder (it scrolls)', (
      tester,
    ) async {
      await pumpHarness(tester);
      final rowH = tester.getSize(find.byType(QueueItemTile).first).height;

      await drag(
        tester,
        titleOf(tester, 'song_00'),
        rowH * 2.5,
        kind: PointerDeviceKind.touch,
      );

      expect(reorders, isEmpty);
    }, variant: mobile);
  });
}

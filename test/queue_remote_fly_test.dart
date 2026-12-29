// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/queue/widgets/queue_view.widget.dart';
import 'package:burbeat/features/remote/state/remote_target.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'remote_control_test.dart' show RemotePlayer;

/// The device controlled: what it's told is only written down.
class FakeTarget implements RemoteTarget {
  final told = <Object?>[];

  @override
  dynamic noSuchMethod(Invocation i) =>
      told.add([i.memberName, ...i.positionalArguments]);
}

/// The queue's animations with "Play on": a tap here plays on another
/// device, which tells its queue a moment later.
void main() {
  Song stream(String id) =>
      Song.stream(youtubeId: id, title: 'Song $id', author: 'Test Band');
  List<Song> songs(String letters) => [
    for (final l in letters.split('')) stream(l * 11),
  ];
  Finder titled(String letter) => find.text('Song ${letter * 11}');

  /// How many copies of [letter]'s song are seen (what's hidden, no).
  int seen(WidgetTester tester, String letter) => titled(letter)
      .evaluate()
      .where(
        (e) => tester
            .widgetList<Opacity>(
              find.ancestor(
                of: find.byWidget(e.widget),
                matching: find.byType(Opacity),
              ),
            )
            .every((o) => o.opacity > 0),
      )
      .length;

  /// Until nothing moves, nor waits (the row played stays hidden a while,
  /// what was done here waits for the other device's word).
  Future<void> settled(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  Future<QueueStateModel> show(WidgetTester tester) async {
    final player = RemotePlayer();
    final queue = QueueStateModel(player);
    addTearDown(queue.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerStateModel>.value(value: player),
          ChangeNotifierProvider.value(value: queue),
        ],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: QueueView(showHeader: false)),
        ),
      ),
    );
    return queue;
  }

  Future<QueueStateModel> controlling(
    WidgetTester tester, {
    String upNext = '',
  }) async {
    final queue = await show(tester);
    queue.player.controlRemotely(FakeTarget());
    queue.mirror(songs: songs('abcd'), index: 0, upNext: songs(upNext));
    await tester.pumpAndSettle();
    return queue;
  }

  testWidgets('a tap while controlling: one copy flies, and stays put', (
    tester,
  ) async {
    final queue = await controlling(tester);
    await tester.tap(titled('c'));
    await tester.pump();
    for (var ms = 0; ms < 330; ms += 30) {
      await tester.pump(const Duration(milliseconds: 30));
      expect(seen(tester, 'c'), lessThanOrEqualTo(ms < 240 ? 1 : 2));
      if (ms < 240) expect(seen(tester, 'c'), 1, reason: 'at $ms ms');
    }
    await tester.pump(const Duration(milliseconds: 600));
    expect(queue.current?.youtubeId, 'c' * 11);
    expect(seen(tester, 'c'), 1);
    expect(titled('b'), findsNothing);
    final rows = [for (final s in queue.baseActive) s];

    // An older report, then the one after the tap: nothing moves.
    queue.mirror(songs: songs('abcd'), index: 0);
    await tester.pump(const Duration(milliseconds: 50));
    expect(queue.current?.youtubeId, 'c' * 11);
    queue.mirror(songs: songs('abcd'), index: 2);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    for (final (i, s) in queue.baseActive.indexed) {
      expect(s, same(rows[i]));
    }
    await settled(tester);
  });

  testWidgets('the same from Up Next', (tester) async {
    final queue = await controlling(tester, upNext: 'xyz');
    await tester.tap(titled('y'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(seen(tester, 'y'), 1);
    await tester.pump(const Duration(seconds: 1));
    expect(queue.current?.youtubeId, 'y' * 11);
    expect(seen(tester, 'x'), 0);

    // There, the song playing goes in its place in the list.
    queue.mirror(songs: songs('aybcd'), index: 1, upNext: songs('z'));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(queue.baseIndex, 1);
    expect(seen(tester, 'y'), 1);
  });

  testWidgets('refused there: it goes back to what it says', (tester) async {
    final queue = await controlling(tester);
    await tester.tap(titled('c'));
    await tester.pump(const Duration(seconds: 1));
    queue.mirror(songs: songs('abcd'), index: 0);
    expect(queue.current?.youtubeId, 'c' * 11);
    await tester.pump(const Duration(seconds: 3));
    expect(queue.current?.youtubeId, 'a' * 11);
    await settled(tester);
    expect(seen(tester, 'b'), 1);
    expect(seen(tester, 'c'), 1);
  });

  testWidgets('it moved on there: its row flies here too', (tester) async {
    final queue = await controlling(tester);
    queue.mirror(songs: songs('abcd'), index: 1);
    await tester.pump();
    final from = tester.getTopLeft(titled('b').last).dy;
    await tester.pump(const Duration(milliseconds: 180));
    expect(seen(tester, 'b'), 1);
    expect(tester.getTopLeft(titled('b').last).dy, lessThan(from));
    expect(tester.hasRunningAnimations, isTrue);
    await settled(tester);
    expect(seen(tester, 'b'), 1);

    // And back.
    queue.mirror(songs: songs('abcd'), index: 0);
    await settled(tester);
    expect(queue.current?.youtubeId, 'a' * 11);
    expect(seen(tester, 'b'), 1);
  });

  testWidgets('played from another device: the row flies on this one', (
    tester,
  ) async {
    final queue = await show(tester);
    queue.setBaseQueue(songs('abcd'));
    await settled(tester);
    final row = tester.getTopLeft(titled('c')).dy;
    queue.playAt(2, tapped: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    // The copy on its way: one, between its row and the top.
    expect(seen(tester, 'c'), 1);
    expect(tester.getTopLeft(titled('c').last).dy, lessThan(row));
    await settled(tester);
    expect(seen(tester, 'c'), 1);
    expect(titled('b'), findsNothing);
  });

  testWidgets('the same song twice: only the one played leaves', (
    tester,
  ) async {
    final queue = await controlling(tester);
    queue.mirror(songs: songs('abb'), index: 0);
    await settled(tester);
    final last = queue.baseActive.last;
    queue.mirror(songs: songs('abb'), index: 1);
    await settled(tester);
    expect(queue.baseActive.last, same(last));
    expect(seen(tester, 'b'), 2);
  });
}

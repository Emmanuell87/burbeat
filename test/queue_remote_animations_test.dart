// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/queue/widgets/queue_view.widget.dart';
import 'package:burbeat/features/remote/state/remote_target.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import 'remote_control_test.dart' show RemotePlayer;

Song _song(String letter) => Song.stream(
  youtubeId: letter * 11,
  title: 'Song $letter',
  author: 'Test Band',
);

/// Another device, as slow as a real one: it does what it's told a moment
/// later, and a moment after that says how its queue is.
class LateDevice implements RemoteTarget {
  LateDevice(this.its);

  /// The queue there, and the one here that controls it.
  final QueueStateModel its;
  late QueueStateModel here;

  static const gets = Duration(milliseconds: 150);
  static const says = Duration(milliseconds: 600);

  void _do(void Function() what) => Timer(gets, () {
    what();
    Timer(says, say);
  });

  /// As Handoff tells it: the list as it plays, with the song from Up Next
  /// put in after where it was. New songs each time.
  void say() {
    final base = [for (final s in its.baseActive) s.youtubeId[0]];
    final playing = its.current!.youtubeId[0];
    var at = its.baseIndex;
    if (base[at] != playing) base.insert(++at, playing);
    here.mirror(
      songs: base.map(_song).toList(),
      index: at,
      upNext: [for (final s in its.upNext) _song(s.youtubeId[0])],
      repeat: its.repeatMode,
      shuffle: its.shuffleEnabled,
    );
  }

  int _at(List<Song> rows, String id) =>
      rows.lastIndexWhere((s) => s.youtubeId == id);

  @override
  bool get hasVolume => false;
  @override
  void next() => _do(its.next);
  @override
  void previous() => _do(its.previous);
  @override
  void jump(int index, String id) =>
      _do(() => its.playAt(_at(its.baseActive, id), tapped: false));
  @override
  void jumpUpNext(int index, String id) =>
      _do(() => its.playNowFromUpNext(_at(its.upNext, id), tapped: false));
  @override
  void addUpNext(Song song) => _do(() => its.addToQueue(song));
  @override
  void playNext(Song song) => _do(() => its.playNext(song));
  @override
  void remove(Song song) => _do(() => its.removeSong(song));
  @override
  void clearUpNext() => _do(its.clearUpNext);
  @override
  void load(
    List<Song> songs, {
    int index = 0,
    bool shuffled = false,
    QueueSource? from,
  }) => _do(() => its.setBaseQueue(songs, startAt: index));
  @override
  void moveInQueue({
    required bool upNext,
    required int from,
    required int to,
    required String id,
  }) => _do(() => upNext ? its.moveUpNext(from, to) : its.moveBase(from, to));
  @override
  void dropFromQueue({
    required bool upNext,
    required int index,
    required String id,
  }) => _do(() => upNext ? its.removeUpNextAt(index) : its.removeBaseAt(index));

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

/// Everything that moves in the queue looks the same while it plays here,
/// while this device controls another ("Play on"), and while another one
/// controls this.
void main() {
  const step = Duration(milliseconds: 20);

  /// What's seen of the songs, by where: "b@120.5" (several, if it's there
  /// twice). Faint copies aren't counted.
  String frame(WidgetTester tester) {
    final out = <String>[];
    for (final e in find.textContaining('Song ').evaluate()) {
      final box = e.renderObject! as RenderBox;
      if (!box.attached || !box.hasSize) continue;
      var seen = 1.0;
      e.visitAncestorElements((a) {
        final w = a.widget;
        if (w is Opacity) seen *= w.opacity;
        if (w is FadeTransition) seen *= w.opacity.value;
        return true;
      });
      if (seen < 0.05) continue;
      final at = box.localToGlobal(Offset.zero);
      final title = (e.widget as Text).data!.substring(5);
      out.add('$title@${at.dx.round()},${at.dy.round()}');
    }
    return (out..sort()).join(' ');
  }

  QueueStateModel model() {
    final queue = QueueStateModel(RemotePlayer());
    addTearDown(queue.dispose);
    return queue;
  }

  Future<void> show(WidgetTester tester, QueueStateModel queue) async {
    await tester.pumpWidget(
      MultiProvider(
        key: UniqueKey(),
        providers: [
          ChangeNotifierProvider<PlayerStateModel>.value(value: queue.player),
          ChangeNotifierProvider.value(value: queue),
        ],
        child: MaterialApp(
          theme: AppTheme.theme.copyWith(platform: TargetPlatform.android),
          home: const Scaffold(body: QueueView(showHeader: false)),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  void fill(QueueStateModel q) {
    q.setBaseQueue([for (final l in 'abcdef'.split('')) _song(l)], startAt: 1);
    for (final l in ['x', 'y', 'z']) {
      q.enqueueUpNext(_song(l));
    }
  }

  /// The frames from the first change after [act] on, until it rests.
  Future<List<String>> film(
    WidgetTester tester,
    Future<void> Function() act,
  ) async {
    final before = frame(tester);
    await act();
    final frames = <String>[];
    for (var i = 0; i < 150; i++) {
      await tester.pump(i == 0 ? Duration.zero : step);
      final now = frame(tester);
      if (frames.isEmpty && now == before) continue;
      frames.add(now);
    }
    while (frames.length > 1 && frames[frames.length - 2] == frames.last) {
      frames.removeLast();
    }
    // The player's own steps and what waits for the other device's word.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    return frames;
  }

  /// No song is seen in two places: a copy flies only while its row is
  /// hidden (they're together for a moment where it lands). Up in Now
  /// Playing, more to the right, the copy fades into it as it gets there.
  void oneOfEach(List<String> frames) {
    for (final (i, f) in frames.indexed) {
      final at = <String, int>{};
      for (final s in f.split(' ')) {
        if (!s.contains('@72,')) continue;
        final y = int.parse(s.split(',').last);
        final other = at.putIfAbsent(s[0], () => y);
        expect((y - other).abs(), lessThan(4), reason: 'frame $i: $f');
      }
    }
  }

  Finder row(String letter) => find.text('Song $letter').last;
  Future<void> drag(WidgetTester tester, String letter, double dy) async {
    final handle = find.byIcon(LucideIcons.equal).evaluate();
    final y = tester.getCenter(row(letter)).dy;
    final e = handle.reduce((a, b) {
      double far(Element e) =>
          ((e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy - y)
              .abs();
      return far(a) <= far(b) ? a : b;
    });
    final box = e.renderObject! as RenderBox;
    final g = await tester.startGesture(
      box.localToGlobal(box.size.center(Offset.zero)),
      kind: PointerDeviceKind.touch,
    );
    for (var i = 0; i < 10; i++) {
      await g.moveBy(Offset(0, dy / 10));
      await tester.pump(step);
    }
    await g.up();
  }

  /// What's done in the queue itself, and what's done to it from elsewhere.
  final inIt = <String, Future<void> Function(WidgetTester, QueueStateModel)>{
    'tap the next': (t, q) => t.tap(row('c')),
    'tap a later one': (t, q) => t.tap(row('e')),
    'tap in Up Next': (t, q) => t.tap(row('x')),
    'tap a later one in Up Next': (t, q) => t.tap(row('z')),
    'swipe away': (t, q) => t.fling(row('d'), const Offset(-500, 0), 2000),
    'swipe away in Up Next': (t, q) =>
        t.fling(row('y'), const Offset(-500, 0), 2000),
    'drag down': (t, q) => drag(t, 'c', 130),
    'drag up in Up Next': (t, q) => drag(t, 'z', -70),
    'clear Up Next': (t, q) async => q.clearUpNext(),
    'remove a song': (t, q) async =>
        q.removeSong(q.baseActive.firstWhere((s) => s.title == 'Song d')),
  };
  final toIt = <String, Future<void> Function(WidgetTester, QueueStateModel)>{
    'next, from Up Next': (t, q) async => q.next(),
    'previous': (t, q) async => q.previous(),
    'add to the queue': (t, q) async => q.addToQueue(_song('w')),
    'play next': (t, q) async => q.playNext(_song('w')),
    'another list': (t, q) async =>
        q.setBaseQueue([for (final l in 'mnop'.split('')) _song(l)]),
  };

  for (final MapEntry(key: name, value: act) in {...inIt, ...toIt}.entries) {
    testWidgets(name, (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final here = model();
      fill(here);
      if (name == 'previous') here.playAt(2);
      await show(tester, here);
      final usual = await film(tester, () => act(tester, here));
      expect(usual, isNotEmpty);
      oneOfEach(usual);

      // Controlling another device.
      final there = model();
      fill(there);
      if (name == 'previous') there.playAt(2);
      final device = LateDevice(there);
      final remote = device.here = model();
      remote.player.controlRemotely(device);
      device.say();
      await show(tester, remote);
      final controlling = await film(tester, () => act(tester, remote));
      expect(controlling, usual, reason: 'controlling');
      expect(remote.current?.youtubeId, there.current?.youtubeId);
      expect(
        [for (final s in remote.upNext) s.youtubeId],
        [for (final s in there.upNext) s.youtubeId],
      );
    });
  }

  // Going on and back with little in the queue: its titles open and close.
  final few = <String, (String, int, String, void Function(QueueStateModel))>{
    'back to the one before the last': ('abc', 2, '', (q) => q.previous()),
    'back with more after it': ('abcd', 2, '', (q) => q.previous()),
    'back with Up Next': ('abc', 2, 'x', (q) => q.previous()),
    'on to the last': ('abc', 1, '', (q) => q.next()),
    'on to the only one in Up Next': ('abc', 2, 'x', (q) => q.next()),
  };
  for (final MapEntry(key: name, value: (list, at, up, act)) in few.entries) {
    testWidgets(name, (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final queue = model();
      queue.setBaseQueue([
        for (final l in list.split('')) _song(l),
      ], startAt: at - 1);
      queue.playAt(at);
      for (final l in up.split('')) {
        queue.enqueueUpNext(_song(l));
      }
      await show(tester, queue);
      final frames = await film(tester, () async => act(queue));
      oneOfEach(frames);
      // It lands where it stays: nothing jumps at the end.
      final last = frames.last.split(' ');
      final before = frames[frames.length - 2].split(' ');
      for (final s in last) {
        expect(before, contains(s));
      }
    });
  }

  // Told by another device, it moves as with a tap or a drag here.
  final told = <String, (String, void Function(QueueStateModel))>{
    'tap the next': ('tap the next', (q) => q.playAt(2, tapped: false)),
    'tap a later one': ('tap a later one', (q) => q.playAt(4, tapped: false)),
    'tap in Up Next': (
      'tap a later one in Up Next',
      (q) => q.playNowFromUpNext(2, tapped: false),
    ),
  };
  for (final MapEntry(key: name, value: (like, order)) in told.entries) {
    testWidgets('told to: $name', (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final here = model();
      fill(here);
      await show(tester, here);
      final usual = await film(tester, () => inIt[like]!(tester, here));
      final controlled = model();
      fill(controlled);
      await show(tester, controlled);
      final seen = await film(tester, () async => order(controlled));
      expect(seen, usual);
    });
  }

  testWidgets('shuffle there: no song is seen twice', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<int> most(QueueStateModel q) async {
      final frames = await film(tester, () async => q.setShuffle(true));
      var most = 0;
      for (final f in frames) {
        final count = <String, int>{};
        for (final s in f.split(' ')) {
          final n = count.update(s[0], (n) => n + 1, ifAbsent: () => 1);
          if (n > most) most = n;
        }
      }
      return most;
    }

    final here = model();
    fill(here);
    await show(tester, here);
    final usual = await most(here);
    final there = model();
    fill(there);
    final device = LateDevice(there);
    final remote = device.here = model();
    remote.player.controlRemotely(device);
    device.say();
    await show(tester, remote);
    expect(await most(remote), lessThanOrEqualTo(usual));
    expect(remote.repeatMode, RepeatMode.off);
  });
}

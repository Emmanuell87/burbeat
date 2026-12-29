// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/platform/app_window.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/state/song_downloads.dart';
import 'package:burbeat/features/downloads/widgets/keep_button.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/streaming/stream_songs.dart';
import 'package:burbeat/shells/desktop/bubble.dart';
import 'package:burbeat/shells/desktop/mini_player.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:provider/provider.dart';

class _Player extends ChangeNotifier implements PlayerStateModel {
  int toggles = 0;
  @override
  bool get isPlaying => false;
  @override
  String? get backgroundUrl => null;
  @override
  String? get title => 'A song';
  @override
  String? get author => 'Someone';
  @override
  Duration get duration => const Duration(minutes: 3);
  @override
  Duration get position => const Duration(minutes: 1);
  @override
  Future<void> playOrPause() async => toggles++;
  @override
  double volume = 0.5;
  @override
  bool get isMuted => volume == 0;
  @override
  Future<void> toggleMute() async => setVolume(isMuted ? 0.5 : 0);
  @override
  Future<void> setVolume(double v) async {
    volume = v;
    notifyListeners();
  }

  @override
  void beginVolumeGesture(double current) {}
  @override
  void endVolumeGesture(double finalValue) {}
  final jumps = <Duration>[];
  @override
  Future<void> seek(Duration to) async => jumps.add(to);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Queue extends ChangeNotifier implements QueueStateModel {
  final moves = <String>[];
  @override
  Song? current;
  @override
  bool shuffleEnabled = false;
  @override
  RepeatMode repeatMode = RepeatMode.off;
  @override
  void setShuffle(bool on) {
    shuffleEnabled = on;
    notifyListeners();
  }

  @override
  void setRepeat(RepeatMode mode) {
    repeatMode = mode;
    notifyListeners();
  }

  @override
  Song? next({bool userInitiated = true}) {
    moves.add('next');
    return null;
  }

  @override
  Song? previous() {
    moves.add('previous');
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Library extends ChangeNotifier implements LibraryModel {
  Song? kept;
  @override
  Song? find(String youtubeId) => kept;
  @override
  bool has(String youtubeId) => kept != null;
  @override
  Future<bool> addStreamed(
    Song song, {
    Future<String?> Function(String youtubeId)? cover,
  }) async {
    kept = song;
    notifyListeners();
    return true;
  }

  @override
  Future<void> replaceFile(String youtubeId, String filePath) async {
    kept = kept!.copyWith(filePath: filePath);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Streams implements StreamSongs {
  @override
  Future<String?> keptCoverFor(String youtubeId) async => null;
  @override
  String? coverUrlOf(String youtubeId) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Downloads that end when the test says.
class _Api implements DownloadService {
  final asked = <({String url, bool replacing})>[];
  Completer<Song> file = Completer();
  @override
  Future<Song> download(
    String url, {
    void Function(double progress)? onProgress,
    DownloadCancel? cancel,
    bool replacing = false,
    String quality = 'high',
  }) {
    asked.add((url: url, replacing: replacing));
    onProgress!(0.4);
    return file.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Counts taps: its state must survive the miniplayer.
class _Shell extends StatefulWidget {
  const _Shell();
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int taps = 0;
  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      onPressed: () => setState(() => taps++),
      child: Text('taps $taps'),
    ),
  );
}

void main() {
  tearDown(() => AppWindow.instance.isMini.value = false);

  testWidgets('the miniplayer shows over the app, which stays as it was', (
    tester,
  ) async {
    final player = _Player();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerStateModel>.value(value: player),
          ChangeNotifierProvider<QueueStateModel>(create: (_) => _Queue()),
        ],
        child: const MaterialApp(home: DesktopRoot(shell: _Shell())),
      ),
    );
    await tester.tap(find.text('taps 0'));
    await tester.pump();
    expect(find.text('taps 1'), findsOneWidget);

    AppWindow.instance.isMini.value = true;
    await tester.pump();
    expect(find.byType(MiniPlayer), findsOneWidget);
    expect(find.text('A song'), findsOneWidget);
    expect(find.text('taps 1'), findsNothing); // hidden

    // Space plays or pauses there.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(player.toggles, 1);

    AppWindow.instance.isMini.value = false;
    await tester.pump();
    expect(find.byType(MiniPlayer), findsNothing);
    expect(find.text('taps 1'), findsOneWidget);
  });

  testWidgets('beside the bubble: its buttons work, a pin instead of the '
      'bubble\'s, and it isn\'t dragged', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final window = AppWindow.instance;
    final was = window.bubble.value;
    addTearDown(() => window.bubble.value = was);
    const area = Rect.fromLTWH(0, 0, 1920, 1040);
    final player = _Player();
    final queue = _Queue();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerStateModel>.value(value: player),
          ChangeNotifierProvider<QueueStateModel>.value(value: queue),
        ],
        child: const MaterialApp(home: Bubble()),
      ),
    );
    expect(find.byType(MiniPlayer), findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    for (final edge in BubbleEdge.values) {
      final at = AppWindow.bubbleLayout(
        area,
        edge,
        area.center,
        300,
        out: true,
      );
      tester.view.physicalSize = at.size;
      window.bubble.value = (
        edge: edge,
        out: true,
        peek: true,
        circle: at.circle,
        mini: at.mini,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(MiniPlayer)), at.mini);
      await mouse.moveTo(at.mini.center);
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.pin), findsOneWidget);
      expect(find.byIcon(LucideIcons.circleDot), findsNothing);
    }
    await tester.tap(find.byIcon(Icons.skip_previous));
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.tap(find.byIcon(Icons.skip_next));
    expect(player.toggles, 1);
    expect(queue.moves, ['previous', 'next']);
    expect(
      find.descendant(
        of: find.byType(MiniPlayer),
        matching: find.byWidgetPredicate(
          (w) => w is GestureDetector && w.onPanStart != null,
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('beside the bubble, each button says what it does, inside the '
      'smallest miniplayer', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final window = AppWindow.instance;
    final was = window.bubble.value;
    addTearDown(() => window.bubble.value = was);
    final library = _Library()
      ..kept = Song.stream(youtubeId: 'abcdefghijk', title: 'A', author: 'S');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    for (final edge in BubbleEdge.values) {
      const area = Rect.fromLTWH(0, 0, 1920, 1040);
      final at = AppWindow.bubbleLayout(
        area,
        edge,
        area.center,
        200,
        out: true,
      );
      tester.view.physicalSize = at.size;
      window.bubble.value = (
        edge: edge,
        out: true,
        peek: true,
        circle: at.circle,
        mini: at.mini,
      );
      await tester.pumpWidget(
        MultiProvider(
          key: ValueKey(edge),
          providers: [
            ChangeNotifierProvider<PlayerStateModel>(create: (_) => _Player()),
            ChangeNotifierProvider<QueueStateModel>(
              create: (_) => _Queue()..current = library.kept,
            ),
            ChangeNotifierProvider<LibraryModel>.value(value: library),
            ChangeNotifierProvider(
              create: (_) => SongDownloads(_Api(), library),
            ),
          ],
          child: MaterialApp(theme: AppTheme.theme, home: const Bubble()),
        ),
      );
      await tester.pumpAndSettle();
      await mouse.moveTo(at.mini.center + const Offset(0, 40));
      await tester.pumpAndSettle();
      for (final name in [
        'Keep it open',
        'Back to the full window',
        'Shuffle: Off',
        'Play',
        'Next',
        'Download (already in your library)',
      ]) {
        await mouse.moveTo(tester.getCenter(find.byTooltip(name)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        final shown = find.text(name);
        expect(shown, findsOneWidget, reason: '$name, $edge');
        final box = tester.getRect(shown);
        expect(at.mini.expandToInclude(box), at.mini, reason: '$name, $edge');
        await mouse.moveTo(at.mini.center + const Offset(0, 40));
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('the mouse over it: shuffle, repeat, the volume and jumping in '
      'the song; held, a slider keeps them wherever the mouse goes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _Player();
    final queue = _Queue();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    for (final side in [200.0, 300.0, 400.0]) {
      // With room around, for the mouse to leave.
      tester.view.physicalSize = const Size(600, 600);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlayerStateModel>.value(value: player),
            ChangeNotifierProvider<QueueStateModel>.value(value: queue),
          ],
          child: MaterialApp(
            theme: ThemeData(
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            home: Align(
              alignment: Alignment.topLeft,
              child: SizedBox.square(
                dimension: side,
                child: const MiniPlayer(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNothing);
      await mouse.moveTo(Offset(side / 2, side / 2 + 40));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The volume's bar, only with the mouse over its icon.
      expect(find.byType(Slider), findsOneWidget);
      await mouse.moveTo(tester.getCenter(find.byIcon(LucideIcons.volume1)));
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNWidgets(2));
      expect(tester.getSize(find.byType(Slider).last).width, greaterThan(60));

      // Nothing over anything else.
      final mini = Offset.zero & Size.square(side);
      final parts = [
        for (final b in find.byType(IconButton).evaluate())
          tester.getRect(find.byWidget(b.widget)),
        for (final s in find.byType(Slider).evaluate())
          tester.getRect(find.byWidget(s.widget)),
        tester.getRect(find.text('A song')),
      ];
      for (final (i, a) in parts.indexed) {
        expect(mini.expandToInclude(a), mini);
        for (final b in parts.skip(i + 1)) {
          expect(
            a.deflate(0.5).overlaps(b.deflate(0.5)),
            isFalse,
            reason: '$a over $b at $side',
          );
        }
      }

      queue
        ..setShuffle(false)
        ..setRepeat(RepeatMode.off);
      await tester.pump();
      await tester.tap(find.byIcon(LucideIcons.shuffle));
      await tester.tap(find.byIcon(LucideIcons.repeat));
      expect(queue.shuffleEnabled, isTrue);
      expect(queue.repeatMode, RepeatMode.all);
      await tester.tap(find.byIcon(LucideIcons.volume1));
      expect(player.volume, 0);
      await player.setVolume(0.5);
      await tester.pump();

      // The volume, dragged out of the miniplayer.
      await mouse.moveTo(tester.getCenter(find.byIcon(LucideIcons.volume1)));
      await tester.pumpAndSettle();
      final volume = tester.getRect(find.byType(Slider).last);
      await mouse.moveTo(volume.center);
      await mouse.down(volume.center);
      await mouse.moveTo(const Offset(580, 580));
      await tester.pumpAndSettle();
      expect(player.volume, 1);
      expect(find.byType(Slider), findsNWidgets(2));
      await mouse.up();
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNothing);
      await player.setVolume(0.5);

      // The song: once, where it's let go.
      await mouse.moveTo(Offset(side / 2, side / 2 + 40));
      await tester.pumpAndSettle();
      player.jumps.clear();
      final song = tester.getRect(find.byType(Slider).first);
      await mouse.moveTo(song.center);
      await mouse.down(song.center);
      await mouse.moveTo(song.centerRight + const Offset(100, 0));
      expect(player.jumps, isEmpty);
      await mouse.up();
      await tester.pumpAndSettle();
      expect(player.jumps, [const Duration(minutes: 3)]);

      // The keyboard still works.
      final before = player.toggles;
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(player.toggles, before + 1);
      await mouse.moveTo(const Offset(590, 590));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('its heart keeps the song and then downloads it, telling how '
      'it goes even after the mouse left', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 600);
    addTearDown(tester.view.reset);
    final library = _Library();
    final api = _Api();
    final queue = _Queue()
      ..current = Song.stream(
        youtubeId: 'abcdefghijk',
        title: 'A song',
        author: 'Someone',
      );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerStateModel>(create: (_) => _Player()),
          ChangeNotifierProvider<QueueStateModel>.value(value: queue),
          ChangeNotifierProvider<LibraryModel>.value(value: library),
          ChangeNotifierProvider(create: (_) => SongDownloads(api, library)),
          Provider<StreamSongs>(create: (_) => _Streams()),
        ],
        child: MaterialApp(
          theme: AppTheme.theme,
          // The app under it, with the messages.
          home: const Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox.square(dimension: 300, child: MiniPlayer()),
            ),
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(590, 590));
    Future<void> over(Offset at) async {
      await mouse.moveTo(at);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));
    }

    double ring() => tester
        .widget<CircularProgressIndicator>(
          find.byType(CircularProgressIndicator),
        )
        .value!;

    await over(const Offset(150, 190));
    final heart = tester.getCenter(find.byIcon(LucideIcons300.heartPlus));
    await over(heart);
    // Twice, in a hurry: it only keeps it.
    await tester.tapAt(heart);
    await tester.pump();
    await tester.tapAt(heart);
    await tester.pump();
    expect(library.kept?.youtubeId, 'abcdefghijk');
    expect(api.asked, isEmpty);
    expect(find.byIcon(LucideIcons.check), findsOneWidget);

    // A moment later, the mouse still there: what it does now is download.
    await tester.pump(KeepButton.rest);
    final arrow = find.byIcon(LucideIcons300.download);
    expect(tester.getCenter(arrow), heart);
    await tester.tapAt(heart);
    await tester.pump();
    expect(api.asked.single.replacing, isTrue);

    // The mouse leaves and comes back: still on its way.
    await over(const Offset(590, 590));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await over(const Offset(150, 190));
    expect(ring(), 0.4);

    // It fails while the mouse is away: it says so when it's back.
    await over(const Offset(590, 590));
    api.file.completeError(Exception('offline'));
    await tester.pump();
    await over(const Offset(150, 190));
    expect(find.byIcon(LucideIcons300.circleAlert), findsOneWidget);

    api.file = Completer();
    await tester.tapAt(heart);
    await tester.pump();
    expect(find.byIcon(LucideIcons300.circleAlert), findsNothing);
    api.file.complete(library.kept!.copyWith(filePath: 'song.opus'));
    await tester.pump();
    await tester.pump();
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    expect(api.asked, hasLength(2));
    // The messages of the app under it go.
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}

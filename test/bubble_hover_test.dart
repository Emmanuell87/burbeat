// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// The bubble (desktop) with the mouse: resting on it, or a click, shows the
// miniplayer beside it, until the mouse leaves; the bubble doesn't move.
// A window and a mouse made up, behind the plugins' channels.

import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/platform/app_window.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final app = AppWindow.instance;
  const away = Offset(600, 900);
  const full = Rect.fromLTWH(200, 100, 1200, 800);
  var bounds = full;
  var dragTo = Offset.zero;
  var mouse = away;

  Matcher isRect(double left, double top) => rectMoreOrLessEquals(
    Offset(left, top) & const Size.square(AppWindow.bubbleSize),
  );

  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  setUpAll(() async {
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('window_manager'), (
      call,
    ) async {
      final args = call.arguments is Map ? call.arguments as Map : const {};
      switch (call.method) {
        case 'getId':
          return 0;
        case 'isFullScreen' || 'isMaximized':
          return false;
        case 'getBounds':
          return {
            'x': bounds.left,
            'y': bounds.top,
            'width': bounds.width,
            'height': bounds.height,
          };
        case 'startDragging':
          mouse = dragTo;
          bounds = const Offset(300, 0) & bounds.size;
          app.onWindowMoved();
        case 'setBounds':
          bounds = Rect.fromLTWH(
            args['x'] as double? ?? bounds.left,
            args['y'] as double? ?? bounds.top,
            args['width'] as double? ?? bounds.width,
            args['height'] as double? ?? bounds.height,
          );
      }
      return null;
    });
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.leanflutter.plugins/screen_retriever'),
      (call) async => switch (call.method) {
        'getCursorScreenPoint' => {'dx': mouse.dx, 'dy': mouse.dy},
        'getAllDisplays' => {
          'displays': [
            {
              'id': '1',
              'size': {'width': 1920.0, 'height': 1080.0},
              'visiblePosition': {'dx': 0.0, 'dy': 0.0},
              'visibleSize': {'width': 1920.0, 'height': 1040.0},
            },
          ],
        },
        _ => null,
      },
    );
    await app.init();
  });

  /// Where the bubble, and the miniplayer beside it, are on the screen.
  Rect circle() => app.bubble.value.circle.shift(bounds.topLeft);
  Rect mini() => app.bubble.value.mini.shift(bounds.topLeft);
  bool peek() => app.bubble.value.peek;

  /// In the bubble, tucked at its edge, the mouse away.
  Future<void> bubble() async {
    mouse = away;
    app
      ..fullScreenOver = ((_) => false)
      ..bubbleHovered(false);
    if (!app.isBubble.value) await app.setBubble(true);
    await wait(700);
    expect(app.isBubble.value, isTrue);
    expect(peek(), isFalse);
  }

  void comeOver() {
    mouse = circle().center;
    app.bubbleHovered(true);
  }

  void leave() {
    mouse = away;
    app.bubbleHovered(false);
  }

  test('the mouse resting on it shows the miniplayer beside it, the bubble '
      'stays; away, it tucks back', () async {
    await bubble();
    final tucked = bounds;
    expect(app.showsPlayer, isFalse);
    comeOver();
    await wait(150);
    expect(circle().right, 1920); // all of it shows, the miniplayer not yet
    expect(peek(), isFalse);
    final out = bounds;
    await wait(400);
    expect(peek(), isTrue);
    expect(app.showsPlayer, isTrue);
    expect(app.isMini.value, isFalse);
    expect(bounds, out); // the bubble is where it was, under the mouse
    expect(mini().size, AppWindow.miniSize);
    expect(mini().right, circle().left - 8);

    // On to the miniplayer, across the gap: it stays.
    app.bubbleHovered(false);
    mouse = Offset(circle().left - 4, circle().center.dy);
    await wait(600);
    mouse = mini().topLeft + const Offset(20, 20);
    await wait(600);
    expect(peek(), isTrue);

    mouse = away;
    await wait(700);
    expect(peek(), isFalse);
    expect(app.isBubble.value, isTrue);
    expect(bounds, tucked);
  });

  test('resized beside the bubble: only it changes, it stays open meanwhile, '
      'and it keeps the size when pinned', () async {
    await bubble();
    comeOver();
    await wait(600);
    expect(peek(), isTrue);
    final (window, still) = (bounds, circle());
    app.bubbleHovered(false);
    app.startPeekResize();
    mouse = away;
    await app.resizePeek(360);
    await wait(600);
    expect(peek(), isTrue);
    expect(mini().size, const Size(360, 360));
    expect(mini().right, circle().left - 8);
    await app.resizePeek(5000);
    expect(mini().size, AppWindow.miniMaximum);
    await app.resizePeek(10);
    expect(mini().size, AppWindow.miniMinimum);
    await app.resizePeek(340);
    expect((bounds, circle()), (window, still));

    final at = mini();
    mouse = at.center;
    await app.endPeekResize();
    await wait(500);
    expect(peek(), isTrue);
    await app.setBubble(false);
    expect(app.isMini.value, isTrue);
    expect(bounds, at);

    // Back to the first size, for the other tests.
    await bubble();
    comeOver();
    await wait(600);
    await app.resizePeek(300);
    leave();
    await wait(700);
    expect(peek(), isFalse);
  });

  test('a slider held beside the bubble: it stays wherever the mouse goes, '
      'until it\'s let go', () async {
    await bubble();
    comeOver();
    await wait(600);
    expect(peek(), isTrue);
    app.bubbleHovered(false);
    app.holdPeek();
    mouse = away;
    await wait(900);
    expect(peek(), isTrue);
    await app.letPeekGo();
    await wait(700);
    expect(peek(), isFalse);
  });

  test('passing over it doesn\'t show it', () async {
    await bubble();
    comeOver();
    await wait(150);
    leave();
    await wait(800);
    expect(peek(), isFalse);
    expect(app.bubble.value.out, isFalse);
  });

  test('over a game on the whole screen, only a click does', () async {
    await bubble();
    final tucked = bounds;
    app.fullScreenOver = (_) => true;
    comeOver();
    await wait(800);
    expect(peek(), isFalse);
    expect(bounds, tucked); // it doesn't even move
    app.bubblePressed();
    await app.bubbleClicked();
    expect(peek(), isTrue);
    expect(circle().right, 1920);
    leave();
    await wait(700);
    expect(peek(), isFalse);
    expect(bounds, tucked);
  });

  test('the app opened again: it hops, then the miniplayer a while', () async {
    await bubble();
    final tucked = bounds;
    final calls = app.bubbleCalls.value;
    await binding.defaultBinaryMessenger.handlePlatformMessage(
      'burbeat/window',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('opened')),
      (_) {},
    );
    expect(app.bubbleCalls.value, calls + 1);
    expect(circle().right, 1920); // all of it shows
    expect(peek(), isFalse);
    await wait(1100);
    expect(peek(), isTrue);
    await wait(700);
    expect(peek(), isTrue); // the mouse is still at the taskbar
    await wait(2200);
    expect(peek(), isFalse);
    expect(bounds, tucked);

    // Called again while it shows: from the start.
    await app.callBubble();
    await wait(1200);
    await app.callBubble();
    await wait(1700);
    expect(peek(), isTrue);
    expect(app.bubbleCalls.value, calls + 3);
    await wait(1900);
    expect(peek(), isFalse);

    // The mouse on it by then: it stays.
    await app.callBubble();
    await wait(1100);
    comeOver();
    await wait(4600);
    expect(peek(), isTrue);
    leave();
    await wait(700);
    expect(peek(), isFalse);

    // Out of the bubble, nothing.
    await app.openFull();
    await app.callBubble();
    expect(app.bubbleCalls.value, calls + 4);
    await wait(1100);
    expect(app.isBubble.value, isFalse);
  });

  test('a click shows it without waiting; another leaves it', () async {
    await bubble();
    comeOver();
    await wait(50);
    app.bubblePressed();
    await app.bubbleClicked();
    expect(peek(), isTrue);
    app.bubblePressed();
    await app.bubbleClicked();
    await wait(600);
    expect(peek(), isTrue);
  });

  test('dragged, at any moment, only the bubble moves; let go with the mouse '
      'on it, the miniplayer comes back', () async {
    await bubble();
    comeOver();
    await wait(600);
    expect(peek(), isTrue);
    mouse = circle().center;
    dragTo = const Offset(700, 30);
    await app.dragBubble();
    await wait(100);
    expect(peek(), isFalse);
    expect(app.bubble.value.edge, BubbleEdge.top);
    // Where the mouse left it, though the window was pushed elsewhere.
    expect(circle().topLeft, const Offset(700 - 24, 0));
    // Far from the edge it went to: the mouse isn't on it any more.
    dragTo = const Offset(700, 300);
    await app.dragBubble();
    await wait(500);
    expect(circle().contains(mouse), isFalse);
    expect(peek(), isFalse);
    // At the edge, under the mouse: nothing else to do.
    dragTo = const Offset(700, 30);
    await app.dragBubble();
    await wait(500);
    expect(circle().contains(mouse), isTrue);
    expect(peek(), isTrue);
    expect(mini().top, circle().bottom + AppWindow.bubbleWave + 8);
    // Over a game on the whole screen, not even then.
    app.fullScreenOver = (_) => true;
    await app.dragBubble();
    await wait(500);
    expect(peek(), isFalse);
    leave();
    await wait(700);
  });

  test('pinned, the miniplayer stays there on its own', () async {
    await bubble();
    comeOver();
    await wait(600);
    final at = mini();
    await app.setBubble(false);
    expect(app.isMini.value, isTrue);
    expect(bounds, at);
    leave();
    await wait(900);
    expect(app.isMini.value, isTrue);
    expect(bounds, at);
  });

  test('where the bubble and the miniplayer were left is kept for the next '
      'run', () async {
    final settings = SettingsService.inMemory();
    app.remember(settings);
    await bubble();
    mouse = circle().center;
    dragTo = const Offset(700, 30);
    await app.dragBubble();
    await wait(100);
    expect(settings.bubblePlace, [700 - 24, 30 - 24]);
    expect(settings.bubbleEdge, 'top');
    leave();
    await wait(700);
    comeOver();
    await wait(600);
    app.startPeekResize();
    await app.resizePeek(340);
    await app.endPeekResize();
    expect(settings.miniSide, 340);

    // Pinned, then dragged: kept without leaving it.
    await app.setBubble(false);
    expect(settings.miniPlace, [bounds.left, bounds.top, 340]);
    bounds = const Rect.fromLTWH(100, 200, 260, 260);
    app.onWindowResized();
    await wait(20);
    expect(settings.miniPlace, [100, 200, 260]);
    expect(settings.miniSide, 260);
    await app.setMini(false);
    bounds = full;
    app.onWindowMoved(); // the full window isn't the miniplayer
    await wait(20);
    expect(settings.miniPlace, [100, 200, 260]);
  });

  test('the next run opens them there, or on a screen if theirs is gone '
      'or smaller', () async {
    Future<Rect> openMini(List<double> place, double side) async {
      final settings = SettingsService.inMemory();
      await settings.setMiniPlace(place);
      await settings.setMiniSide(side);
      app.remember(settings);
      await app.setMini(true);
      final at = bounds;
      await app.setMini(false);
      return at;
    }

    expect(
      await openMini([100, 200, 260], 260),
      const Rect.fromLTWH(100, 200, 260, 260),
    );
    // Resized beside the bubble since: it still fits.
    expect(
      await openMini([1700, 800, 200], 400),
      const Rect.fromLTWH(1920 - 408, 1040 - 408, 400, 400),
    );
    expect(
      await openMini([3000, 200, 300], 300),
      const Rect.fromLTWH(1920 - 308, 200, 300, 300),
    );
    expect((await openMini([100, 200, 900], 900)).width, 400);

    Future<Rect> openBubble(double x, double y, String edge) async {
      final settings = SettingsService.inMemory();
      await settings.setBubblePlace([x, y], edge);
      app.remember(settings);
      await bubble();
      final at = circle();
      await app.openFull();
      return at;
    }

    const tucked = AppWindow.bubbleSize * AppWindow.bubbleTucked;
    expect(await openBubble(0, 500, 'left'), isRect(-tucked, 500));
    expect(await openBubble(676, 0, 'top'), isRect(676, -tucked));
    expect(
      await openBubble(5000, 3000, 'right'),
      isRect(1920 - 48 + tucked, 1040 - 48 - 8),
    );
  });

  test('from the bubble to the full window, as it was', () async {
    await bubble();
    await app.openFull();
    expect(app.isBubble.value, isFalse);
    expect(app.isMini.value, isFalse);
    expect(bounds, full);
    await app.setMini(true);
    await app.openFull();
    expect(app.isMini.value, isFalse);
    expect(bounds, full);
  });

  test('another song: a hop, but not under a full screen', () async {
    await bubble();
    final songs = app.bubbleSongs.value;
    await app.songChanged();
    expect(app.bubbleSongs.value, songs + 1);
    await app.songChanged(); // still hopping
    expect(app.bubbleSongs.value, songs + 1);
    await wait(700);
    app.fullScreenOver = (_) => true;
    await app.songChanged();
    expect(app.bubbleSongs.value, songs + 1);
    app.fullScreenOver = (_) => false;
    await app.songChanged();
    expect(app.bubbleSongs.value, songs + 2);
    await wait(700);
  });
}

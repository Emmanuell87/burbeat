// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/platform/foreground.dart';
import 'package:burbeat/core/platform/window_frame.dart';
import 'package:burbeat/core/utils/logging.dart';

/// The side of a screen the bubble sticks to. Not the bottom: the taskbar is
/// usually there.
enum BubbleEdge { left, right, top }

typedef BubbleState = ({
  BubbleEdge edge,
  bool out,
  bool peek,
  Rect circle,
  Rect mini,
});

/// Desktop window control (fullscreen, the miniplayer) shared by the whole
/// app.
///
/// - [isFullScreen] mirrors the real window state, including changes made
///   outside the app (e.g. the OS), so UI can listen to it.
/// - F11 toggles fullscreen and Esc leaves it, from anywhere in the app.
/// - [isMini]: the window shrunk to the miniplayer (always on top).
/// - [isBubble]: the window shrunk further, to the app's character at a
///   screen's edge (always on top). The mouse resting on it, or a click, shows the
///   miniplayer beside it until the mouse leaves. The bubble stays where it
///   is, under the mouse: it can always be dragged.
/// - No-op on mobile.
class AppWindow with WindowListener {
  AppWindow._() {
    for (final mode in [isFullScreen, isMini, isBubble]) {
      mode.addListener(_updateStrip);
    }
  }
  static final AppWindow instance = AppWindow._();

  static bool get _isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  static bool _ready = false;

  /// True once the native plugin initialized. False on mobile, or if the
  /// plugin failed (e.g. after a hot restart that added it — needs a full
  /// rebuild); the fullscreen UI hides itself instead of crashing.
  static bool get isSupported => _ready;
  @visibleForTesting
  static set isSupported(bool value) => _ready = value;

  final ValueNotifier<bool> isFullScreen = ValueNotifier(false);

  /// The window is the miniplayer: small, square, without a title bar,
  /// always on top.
  final ValueNotifier<bool> isMini = ValueNotifier(false);

  /// The app's top strip is the window's title bar too: it moves the window
  /// and has its buttons, at the right end. Only on Windows, and only the
  /// full window: neither the miniplayer, the bubble nor full screen.
  final ValueNotifier<bool> hasStrip = ValueNotifier(false);

  static const double stripHeight = 48;
  static const double stripButtonWidth = 46;

  final ValueNotifier<bool> isMaximized = ValueNotifier(false);

  void _updateStrip() {
    final on =
        _ready &&
        Platform.isWindows &&
        !isFullScreen.value &&
        !isMini.value &&
        !isBubble.value;
    if (on == hasStrip.value) return;
    hasStrip.value = on;
    _runner
        .invokeMethod<void>('strip', on)
        .catchError((Object e) => logW('[AppWindow] strip: $e'));
  }

  Future<void> toggleMaximized() async {
    try {
      await (await windowManager.isMaximized()
          ? windowManager.unmaximize()
          : windowManager.maximize());
    } catch (e) {
      logW('[AppWindow] maximize: $e');
    }
  }

  /// The full window without Windows' own title bar (see [hasStrip]).
  Future<void> _titleBar() => windowManager.setTitleBarStyle(
    Platform.isWindows ? TitleBarStyle.hidden : TitleBarStyle.normal,
  );

  /// The miniplayer's first size; it can be resized, square, between
  /// [miniMinimum] and [miniMaximum].
  static const Size miniSize = Size(300, 300);
  static const Size miniMinimum = Size(200, 200);
  static const Size miniMaximum = Size(400, 400);

  /// The window before the miniplayer, to go back to it.
  Rect? _fullBounds;
  bool _wasMaximized = false;

  /// Where the miniplayer was: it opens there again.
  Rect? _miniBounds;

  /// The miniplayer's side, wherever it was last resized: on its own or
  /// beside the bubble.
  double _miniSide = miniSize.width;

  void _keepMini(Rect bounds) {
    _miniBounds = bounds;
    _miniSide = bounds.width;
    unawaited(_settings?.setMiniPlace([bounds.left, bounds.top, bounds.width]));
    unawaited(_settings?.setMiniSide(_miniSide));
  }

  /// Where the places of the miniplayer and the bubble are kept.
  SettingsService? _settings;

  /// The miniplayer and the bubble go back to where [settings] says they
  /// were left, and are kept there from now on.
  void remember(SettingsService settings) {
    _settings = settings;
    if (settings.miniPlace case [final x, final y, final side]) {
      _miniBounds = Rect.fromLTWH(x, y, side, side);
      _miniSide = side;
    }
    _miniSide = (settings.miniSide ?? _miniSide).clamp(
      miniMinimum.width,
      miniMaximum.width,
    );
    final edge = BubbleEdge.values.asNameMap()[settings.bubbleEdge];
    if (settings.bubblePlace case [final x, final y] when edge != null) {
      _bubbleAt = Offset(x, y);
      final now = bubble.value;
      bubble.value = (
        edge: edge,
        out: now.out,
        peek: now.peek,
        circle: now.circle,
        mini: now.mini,
      );
    }
  }

  /// The window is the bubble: the app's character, a bubble with a wave,
  /// at the left, right or top edge of a screen, partly out of it until the
  /// mouse comes.
  final ValueNotifier<bool> isBubble = ValueNotifier(false);

  /// The bubble's size, without its wave. The window is larger, always the same: the
  /// miniplayer fits beside the bubble without the window changing (it would
  /// flicker), and what doesn't show is cut out of it.
  static const double bubbleSize = 48;
  static const double _peekGap = 8;

  /// How far the wave goes from the bubble: over it or, at the top edge,
  /// under it.
  static const double bubbleWave = 18;

  /// Where the wave may be, for the bubble at [circle]. Its tallest part is
  /// away from the side's edge, and leans when the bubble is tucked.
  static Rect wavePlace(BubbleEdge edge, Rect circle) => switch (edge) {
    BubbleEdge.left => Rect.fromLTRB(
      circle.center.dx - 18,
      circle.top - bubbleWave,
      circle.right,
      circle.top,
    ),
    BubbleEdge.right => Rect.fromLTRB(
      circle.left,
      circle.top - bubbleWave,
      circle.center.dx + 18,
      circle.top,
    ),
    BubbleEdge.top => Rect.fromLTRB(
      circle.center.dx - 18,
      circle.bottom,
      circle.center.dx + 14,
      circle.bottom + bubbleWave,
    ),
  };

  /// Towards the inside of the screen, from [edge].
  static Offset inwards(BubbleEdge edge) => switch (edge) {
    BubbleEdge.left => const Offset(1, 0),
    BubbleEdge.right => const Offset(-1, 0),
    BubbleEdge.top => const Offset(0, 1),
  };

  /// Where the bubble at [circle] and its wave may be while it hops.
  @visibleForTesting
  static Rect hopPlace(BubbleEdge edge, Rect circle) {
    final all = circle.expandToInclude(wavePlace(edge, circle));
    return all.expandToInclude(all.shift(inwards(edge) * bubbleHopReach));
  }

  /// Of the bubble at its edge, the part out of the screen while the mouse
  /// isn't over it.
  static const double bubbleTucked = 0.4;

  /// Where the bubble sits: its edge, whether all of it shows
  /// ([out]) or part of it is off the screen, whether the miniplayer shows
  /// beside it ([peek]), and where the two are in the window.
  final ValueNotifier<BubbleState> bubble = ValueNotifier((
    edge: BubbleEdge.right,
    out: false,
    peek: false,
    circle: Offset.zero & const Size.square(bubbleSize),
    mini: Rect.zero,
  ));

  /// Whether what plays shows anywhere: the bubble alone doesn't tell.
  bool get showsPlayer => !isBubble.value || bubble.value.peek;

  /// Where it was let go (its place along the edge), and the screen's work
  /// area.
  Offset? _bubbleAt;
  Rect? _bubbleArea;
  Size? _bubbleWindow;

  /// Where on the bubble the mouse holds it, while it's dragged.
  Offset? _grab;

  /// How long the mouse rests on the bubble before the miniplayer shows
  /// (passing over it, on the way to the screen's edge, doesn't), and how
  /// long it's away before it goes.
  static const Duration bubbleRest = Duration(milliseconds: 300);
  static const Duration linger = Duration(milliseconds: 300);

  Timer? _peekTimer;

  /// The app opened while it's the bubble (its button in the taskbar, a
  /// shortcut): how many times. Each one, the bubble hops inside the screen
  /// and then shows the miniplayer for a while: it was forgotten there.
  final ValueNotifier<int> bubbleCalls = ValueNotifier(0);

  /// How long it hops and how far, and how long the miniplayer stays then.
  static const Duration bubbleHop = Duration(milliseconds: 500);
  static const double bubbleHopReach = 24;

  /// (And [linger] more.)
  static const Duration bubbleCalled = Duration(milliseconds: 1700);

  Timer? _callTimer;
  bool _hopping = false;

  void _stopCall() {
    _callTimer?.cancel();
    _songTimer?.cancel();
    _hopping = false;
  }

  /// The songs that started while it's the bubble: each one, a small hop.
  final ValueNotifier<int> bubbleSongs = ValueNotifier(0);
  static const double bubbleSongReach = 9;
  Timer? _songTimer;

  /// Another song started (see [bubbleSongs]). Not over a game or a video on
  /// the whole screen, nor while the bubble is busy with something else.
  Future<void> songChanged() async {
    bool busy() =>
        !isBubble.value ||
        _changing ||
        _grab != null ||
        _hopping ||
        (_callTimer?.isActive ?? false);
    if (busy()) return;
    try {
      if (await covered() || busy()) return;
      _hopping = true;
      await _clipBubble();
      if (!_hopping) return; // something else began meanwhile
      bubbleSongs.value++;
      _songTimer = Timer(bubbleHop, () async {
        _hopping = false;
        if (!isBubble.value) return;
        try {
          await _clipBubble();
        } catch (e) {
          logW('[AppWindow] bubble: $e');
        }
      });
    } catch (e) {
      _hopping = false;
      logW('[AppWindow] bubble: $e');
    }
  }

  /// Whether a game or a video fills the screen the window is on.
  Future<bool> covered() async => fullScreenOver(await windowManager.getId());

  /// The runner tells here that the app was opened again.
  static const _runner = MethodChannel('burbeat/window');
  bool _mouseOver = false;

  /// The bubble was just pressed or dragged: the mouse still on it isn't
  /// resting there. Until it leaves.
  bool _touched = false;

  Timer? _awayWatch;
  DateTime? _awaySince;

  /// Whether another app fills our screen (tests).
  @visibleForTesting
  bool Function(int window) fullScreenOver = Foreground.fullScreenOver;

  /// The window in front when the mouse came: the keyboard goes back to it
  /// after a click on the bubble or the miniplayer beside it.
  int _frontBefore = 0;

  /// The window is changing: another change waits for nobody.
  bool _changing = false;

  /// Smallest *content* area the app allows (logical px, what Flutter
  /// lays out). Below this the layout stops making sense (picked by the
  /// user).
  static const Size minimumContentSize = Size(720, 560);

  /// The window's name with nothing playing.
  static const appName = 'Burbeat';
  String _name = appName;

  /// Names the window after the song playing, for the taskbar and Alt+Tab; with no [title], after the app. Cheap to call again with
  /// the same one.
  void nameAfter({String? title, String? author}) {
    final name = [
      for (final part in [title, if (title != null) author])
        if (part != null && part.isNotEmpty) part,
    ].join(' • ');
    final next = name.isEmpty ? appName : name;
    if (!_ready || next == _name) return;
    _name = next;
    windowManager
        .setTitle(next)
        .catchError((Object e) => logW('[AppWindow] name not changed: $e'));
  }

  /// Never throws: a window-control failure must not block app startup.
  Future<void> init() async {
    if (!_isDesktop || _ready) return;
    try {
      await windowManager.ensureInitialized();
      isFullScreen.value = await windowManager.isFullScreen();
      windowManager.addListener(this);
      HardwareKeyboard.instance.addHandler(_onKey);
      _runner.setMethodCallHandler((call) async {
        if (call.method != 'opened') return;
        if (isBubble.value) logD('[AppWindow] opened again: ${call.arguments}');
        await callBubble();
      });
      // Before the window shows.
      await _titleBar();
      isMaximized.value = await windowManager.isMaximized();
      _ready = true;
      _updateStrip();
      // The frame size is only known once the window shows the first frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyMinimumSize());
    } catch (e) {
      logW('[AppWindow] fullscreen unavailable: $e');
    }
  }

  /// `setMinimumSize` limits the whole window (title bar + borders), while
  /// [minimumContentSize] is about the content. Measures the real frame
  /// (it varies with display scale and OS version) and adds it.
  ///
  /// The frame can't be measured in every moment (before the first frame,
  /// while fullscreen, or mid hot restart the view may report no size). In
  /// that case it tries again shortly instead of applying the content size
  /// alone, which would let the content shrink by the frame (704×521).
  Future<void> _applyMinimumSize([int attempt = 0]) async {
    const maxAttempts = 20;
    try {
      final view = WidgetsBinding.instance.platformDispatcher.views.first;
      final content = view.physicalSize / view.devicePixelRatio;
      final window = await windowManager.getSize();
      final frameW = window.width - content.width;
      final frameH = window.height - content.height;

      // A real window always has a frame (without a title bar, the borders
      // to resize it), so one of 0 or less means the sizes aren't settled
      // yet.
      final measurable =
          !content.isEmpty &&
          !isFullScreen.value &&
          frameH > 0 &&
          frameH < 200 &&
          frameW >= 0 &&
          frameW < 200;
      if (!measurable) {
        if (attempt < maxAttempts) {
          Future.delayed(
            const Duration(milliseconds: 250),
            () => _applyMinimumSize(attempt + 1),
          );
        } else if (!isFullScreen.value) {
          logW('[AppWindow] window frame not measurable; minimum without it');
          await windowManager.setMinimumSize(minimumContentSize);
        }
        return;
      }

      final minimum = Size(
        minimumContentSize.width + frameW,
        minimumContentSize.height + frameH,
      );
      logD(
        '[AppWindow] frame ${frameW.toStringAsFixed(0)}×'
        '${frameH.toStringAsFixed(0)} → window minimum '
        '${minimum.width.toStringAsFixed(0)}×'
        '${minimum.height.toStringAsFixed(0)}',
      );
      await windowManager.setMinimumSize(minimum);
    } catch (e) {
      logW('[AppWindow] could not set minimum size: $e');
    }
  }

  Future<void> setFullScreen(bool value) async {
    if (!isSupported || value == isFullScreen.value || _fullChanging) return;
    _fullChanging = true;
    try {
      final window = await windowManager.getId();
      if (value) _maximized = WindowFrame.unmaximize(window);
      await windowManager.setFullScreen(value);
      // The listener confirms it; set now so the UI reacts immediately.
      isFullScreen.value = value;
      final maximized = _maximized;
      if (!value && maximized != null) {
        _maximized = null;
        WindowFrame.maximizeAgain(window, maximized);
      }
    } finally {
      _fullChanging = false;
    }
  }

  bool _fullChanging = false;

  /// The window was maximized before the full screen: its size when it
  /// isn't.
  ({int left, int top, int right, int bottom})? _maximized;

  Future<void> toggleFullScreen() => setFullScreen(!isFullScreen.value);

  /// The window becomes the miniplayer ([on]), or goes back to how it was.
  /// The first time it goes to the screen's bottom right corner; then
  /// where it was left, also in another run ([remember]).
  Future<void> setMini(bool on) async {
    if (!isSupported || on == isMini.value || _changing) return;
    _changing = true;
    _stopAwayWatch();
    try {
      if (on) {
        await _leaveFull();
        isMini.value = true; // the UI changes at once
        await _miniWindow(await _miniAgain());
      } else {
        _keepMini(await windowManager.getBounds());
        isMini.value = false;
        await _backToFull();
      }
    } catch (e) {
      logW('[AppWindow] miniplayer: $e');
    } finally {
      _changing = false;
    }
  }

  /// The window becomes the bubble ([on]), from the full window or the
  /// miniplayer; off, the miniplayer, which stays: where it shows beside the
  /// bubble.
  Future<void> setBubble(bool on) async {
    if (!isSupported || on == isBubble.value || _changing) return;
    _changing = true;
    _peekTimer?.cancel();
    _stopCall();
    _touched = false;
    _stopAwayWatch();
    try {
      if (on) {
        if (isMini.value) {
          _keepMini(await windowManager.getBounds());
        } else {
          await _leaveFull();
        }
        final was = bubble.value;
        bubble.value = (
          edge: was.edge,
          out: false,
          peek: false,
          circle: was.circle,
          mini: was.mini,
        );
        isMini.value = false;
        isBubble.value = true;
        await windowManager.setAspectRatio(0);
        WindowFrame.remove(await windowManager.getId());
        await windowManager.setAsFrameless(); // all of it is the app's
        await windowManager.setHasShadow(false);
        // Round: what's around the circle is see-through.
        await windowManager.setBackgroundColor(const Color(0x00000000));
        // Where it was let go; that screen may be gone, or another size.
        _bubbleArea = await _workArea(
          _bubbleAt?.translate(bubbleSize / 2, bubbleSize / 2),
        );
        _bubbleWindow = null;
        await windowManager.setAlwaysOnTop(true);
        await _placeBubble(out: false);
      } else {
        final area = _bubbleArea ?? await _workArea(null);
        final at = _layout(area, out: true);
        isBubble.value = false;
        isMini.value = true;
        await _unbubble();
        final mini = at.mini.shift(at.window);
        _keepMini(mini);
        await _miniWindow(mini);
        WindowFrame.clip(await windowManager.getId(), null);
      }
    } catch (e) {
      logW('[AppWindow] bubble: $e');
    } finally {
      _changing = false;
    }
  }

  /// Back to the full window, from the miniplayer or the bubble.
  Future<void> openFull() async {
    if (!isBubble.value) return setMini(false);
    if (_changing) return;
    _changing = true;
    _peekTimer?.cancel();
    _stopCall();
    _stopAwayWatch();
    try {
      isBubble.value = false;
      await _unbubble();
      await _backToFull();
      WindowFrame.clip(await windowManager.getId(), null);
    } catch (e) {
      logW('[AppWindow] bubble: $e');
    } finally {
      _changing = false;
    }
  }

  /// The window has its frame and background again. Still cut: whole, it
  /// would flash before it's in its place.
  Future<void> _unbubble() async {
    final window = await windowManager.getId();
    if (Platform.isWindows) {
      WindowFrame.clearBackground(window);
    } else {
      await windowManager.setBackgroundColor(const Color(0xFF000000));
    }
    WindowFrame.restore(window);
  }

  /// Runs [then] once the mouse has been away from the window's [parts] (on
  /// the screen, given the window's place) for [linger].
  void _onceAway(
    List<Rect> Function(Rect window) parts,
    Future<void> Function() then,
  ) {
    _awayWatch?.cancel();
    _awaySince = null;
    _awayWatch = Timer.periodic(const Duration(milliseconds: 100), (t) async {
      try {
        final cursor = await screenRetriever.getCursorScreenPoint();
        final at = await windowManager.getBounds();
        if (!t.isActive) return;
        // Their border too: a pixel off isn't leaving.
        if (parts(at).any((r) => r.inflate(6).contains(cursor))) {
          _awaySince = null;
          return;
        }
      } catch (_) {
        return;
      }
      final since = _awaySince ??= DateTime.now();
      if (DateTime.now().difference(since) < linger) return;
      t.cancel();
      await then();
    });
  }

  void _stopAwayWatch() {
    _awayWatch?.cancel();
    _awayWatch = null;
  }

  /// The mouse came over the bubble: all of it shows and, if it rests
  /// there, the miniplayer. Once the mouse has left them (watched: the
  /// bubble moving could leave it just outside), it tucks back. With a game
  /// or a video on the whole screen, nothing: there the mouse goes to the
  /// edges for other things.
  void bubbleHovered(bool over) {
    _mouseOver = over;
    if (!isBubble.value) return;
    if (over) {
      unawaited(_mouseCame());
    } else {
      _peekTimer?.cancel();
    }
  }

  Future<void> _mouseCame() async {
    try {
      final window = await windowManager.getId();
      if (!_mouseOver || !isBubble.value) return;
      if (Foreground.current != window) _frontBefore = Foreground.current;
      if (fullScreenOver(window)) return;
      if (!_touched && !bubble.value.peek) {
        _peekTimer?.cancel();
        _peekTimer = Timer(bubbleRest, () => _showPeek(true));
      }
      if (!bubble.value.out) await _placeQuietly(out: true);
      _tuckOnceAway();
    } catch (e) {
      logW('[AppWindow] bubble: $e');
    }
  }

  /// A click on the bubble: the miniplayer without waiting (over a game, the
  /// only way).
  Future<void> bubbleClicked() async {
    if (!isBubble.value) return;
    try {
      if (!bubble.value.out) await _placeQuietly(out: true);
      await _showPeek(true);
      _tuckOnceAway();
    } catch (e) {
      logW('[AppWindow] bubble: $e');
    }
  }

  /// See [bubbleCalls].
  Future<void> callBubble() async {
    if (!isBubble.value || _changing || _grab != null) return;
    _peekTimer?.cancel();
    _stopCall();
    _stopAwayWatch();
    try {
      _frontBefore = 0; // the one from before the taskbar
      _hopping = true;
      await _placeBubble(out: true);
      bubbleCalls.value++;
      _callTimer = Timer(bubbleHop, () async {
        try {
          _hopping = false;
          if (!isBubble.value) return;
          await _showPeek(true);
          await _clipBubble();
          _callTimer = Timer(bubbleCalled, _tuckOnceAway);
        } catch (e) {
          logW('[AppWindow] bubble: $e');
        }
      });
    } catch (e) {
      logW('[AppWindow] bubble: $e');
    }
  }

  void _tuckOnceAway() => _onceAway(
    (window) => [
      bubble.value.circle.shift(window.topLeft),
      wavePlace(bubble.value.edge, bubble.value.circle).shift(window.topLeft),
      if (bubble.value.peek) bubble.value.mini.shift(window.topLeft),
    ],
    () async {
      if (!isBubble.value) return;
      _touched = false;
      _peekTimer?.cancel();
      await hidePeek();
      await _placeQuietly(out: false);
    },
  );

  /// The miniplayer beside the bubble goes; the keyboard, if a click brought
  /// it here, back to the app that had it.
  Future<void> hidePeek() async {
    await _showPeek(false);
    await peekUsed();
  }

  Future<void> _showPeek(bool on) async {
    final at = bubble.value;
    if (!isBubble.value || on == at.peek) return;
    bubble.value = (
      edge: at.edge,
      out: at.out,
      peek: on,
      circle: at.circle,
      mini: at.mini,
    );
    try {
      await _clipBubble();
    } catch (e) {
      logW('[AppWindow] bubble: $e');
    }
  }

  /// The miniplayer beside the bubble is being resized: it stays open until
  /// [endPeekResize], wherever the mouse goes.
  void startPeekResize() => holdPeek();

  /// Something of the miniplayer beside the bubble is held (a slider): it
  /// stays until [letPeekGo], wherever the mouse goes.
  void holdPeek() {
    if (!isBubble.value) return;
    _stopCall();
    _stopAwayWatch();
  }

  Future<void> letPeekGo() async {
    if (!isBubble.value) return;
    _tuckOnceAway();
    await peekUsed();
  }

  /// The miniplayer beside the bubble, [side] wide or the nearest it can be.
  /// The window doesn't change: there's room in it for the largest.
  Future<void> resizePeek(double side) async {
    final area = _bubbleArea;
    final at = bubble.value;
    if (!isBubble.value || !at.peek || area == null) return;
    _miniSide = side;
    final mini = _layout(area, out: at.out).mini;
    _miniSide = mini.width;
    if (mini == at.mini) return;
    bubble.value = (
      edge: at.edge,
      out: at.out,
      peek: true,
      circle: at.circle,
      mini: mini,
    );
    try {
      await _clipBubble();
    } catch (e) {
      logW('[AppWindow] bubble: $e');
    }
  }

  Future<void> endPeekResize() async {
    if (!isBubble.value) return;
    unawaited(_settings?.setMiniSide(_miniSide));
    await letPeekGo();
  }

  /// Cuts out of the window what doesn't show.
  Future<void> _clipBubble() async {
    final scale = windowManager.getDevicePixelRatio();
    final at = bubble.value;
    WindowFrame.clip(await windowManager.getId(), [
      for (final r in [
        at.circle,
        wavePlace(at.edge, at.circle),
        if (at.peek) at.mini,
        if (_hopping) hopPlace(at.edge, at.circle),
      ])
        Rect.fromLTRB(
          r.left * scale,
          r.top * scale,
          r.right * scale,
          r.bottom * scale,
        ),
    ]);
  }

  /// The mouse button went down on the bubble: a click or a drag, it isn't
  /// resting there.
  void bubblePressed() {
    _peekTimer?.cancel();
    _stopCall();
    _touched = true;
  }

  /// The bubble starts to be dragged: only it moves.
  Future<void> dragBubble() async {
    bubblePressed();
    _awayWatch?.cancel();
    await _showPeek(false);
    final window = await windowManager.getBounds();
    _grab =
        await screenRetriever.getCursorScreenPoint() -
        window.topLeft -
        bubble.value.circle.topLeft;
    await windowManager.startDragging();
    _grab = null;
    _dropped(); // let go where it was: nothing tells it moved
  }

  /// The bubble was let go. With the mouse still on it, the miniplayer
  /// shows as if it had just come.
  void _dropped() {
    _touched = false;
    _tuckOnceAway();
    _peekTimer?.cancel();
    _peekTimer = Timer(bubbleRest, () async {
      try {
        final cursor = await screenRetriever.getCursorScreenPoint();
        final window = await windowManager.getBounds();
        if (!isBubble.value || _grab != null) return;
        if (!bubble.value.circle.shift(window.topLeft).contains(cursor)) return;
        if (fullScreenOver(await windowManager.getId())) return;
        await _showPeek(true);
      } catch (e) {
        logW('[AppWindow] bubble: $e');
      }
    });
  }

  /// A button of the miniplayer beside the bubble was used: the keyboard
  /// goes back to the app that had it.
  Future<void> peekUsed() async =>
      Foreground.giveBack(_frontBefore, window: await windowManager.getId());

  Future<void> _placeQuietly({required bool out}) async => Foreground.keep(
    await windowManager.getId(),
    () => _placeBubble(out: out),
  );

  /// The bubble at its edge: all of it on the screen ([out]), or partly off
  /// it.
  Future<void> _placeBubble({required bool out}) async {
    final area = _bubbleArea;
    if (area == null) return;
    final at = _layout(area, out: out);
    bubble.value = (
      edge: bubble.value.edge,
      out: out,
      peek: bubble.value.peek,
      circle: at.circle,
      mini: at.mini,
    );
    await _clipBubble();
    if (_bubbleWindow != at.size) {
      _bubbleWindow = at.size;
      await windowManager.setMinimumSize(at.size);
      await windowManager.setMaximumSize(at.size);
      await windowManager.setSize(at.size);
    }
    final scale = windowManager.getDevicePixelRatio();
    final window = await windowManager.getId();
    if (!WindowFrame.move(window, at.window * scale)) {
      await windowManager.setPosition(at.window);
    }
  }

  ({Offset window, Size size, Rect circle, Rect mini}) _layout(
    Rect area, {
    required bool out,
  }) => bubbleLayout(
    area,
    bubble.value.edge,
    _bubbleAt ?? Offset(area.left, area.top + area.height * 0.4),
    _miniSide,
    out: out,
  );

  /// The bubble at [edge] of [area] (as [bubblePlace]) and the miniplayer
  /// beside it, [side] wide or what fits, towards the inside of the screen:
  /// where the window goes and, in it, where they are. The window has room
  /// for the largest miniplayer, so resizing it doesn't change the window;
  /// and it's the same inside with [out] or without, so showing all of the
  /// bubble only moves it.
  @visibleForTesting
  static ({Offset window, Size size, Rect circle, Rect mini}) bubbleLayout(
    Rect area,
    BubbleEdge edge,
    Offset at,
    double side, {
    required bool out,
  }) {
    const taken = bubbleSize + bubbleWave + _peekGap;
    final most = math.max(
      miniMinimum.width,
      math.min(miniMaximum.width, area.shortestSide - taken - 8),
    );
    final place = bubblePlace(area, edge, at, out: true);
    final circle = place & const Size.square(bubbleSize);
    Rect beside(double side) {
      final centered = circle.center - Offset(side / 2, side / 2);
      return _inside(area, switch (edge) {
            BubbleEdge.left => Offset(circle.right + _peekGap, centered.dy),
            BubbleEdge.right => Offset(
              circle.left - _peekGap - side,
              centered.dy,
            ),
            BubbleEdge.top => Offset(
              centered.dx,
              circle.bottom + bubbleWave + _peekGap,
            ),
          }, side) &
          Size.square(side);
    }

    final corner = circle
        .expandToInclude(wavePlace(edge, circle))
        .expandToInclude(beside(most))
        .topLeft;
    return (
      window: corner + (bubblePlace(area, edge, at, out: out) - place),
      size: Size.square(most + taken),
      circle: circle.shift(-corner),
      mini: beside(side.clamp(miniMinimum.width, most)).shift(-corner),
    );
  }

  /// Where a border or corner of the miniplayer beside the bubble ([grip])
  /// goes for each pixel it grows, for the drag to follow the mouse.
  static Offset gripMoves(BubbleState at, Alignment grip) {
    final off = at.mini.center - at.circle.center;
    // Centered on the bubble both ends move half; against the screen's end,
    // only the other one does.
    double along(double end, double off) => switch (off) {
      _ when off.abs() < 1 => end / 2,
      _ when off.sign == end => end,
      _ => 0,
    };
    final moves = at.edge == BubbleEdge.top
        ? Offset(along(grip.x, off.dx), grip.y)
        : Offset(grip.x, along(grip.y, off.dy));
    // An end that can't move: the other one does.
    return moves == Offset.zero ? Offset(grip.x, grip.y) : moves;
  }

  /// The bubble's top left corner at [edge] of [area], as near [at] as it
  /// goes with its wave on the screen. [out]: right against the edge, with no
  /// gap where the mouse would miss it.
  @visibleForTesting
  static Offset bubblePlace(
    Rect area,
    BubbleEdge edge,
    Offset at, {
    required bool out,
  }) {
    final off = out ? 0.0 : bubbleSize * bubbleTucked;
    final along = _inside(area, at, bubbleSize);
    final down = math.max(along.dy, area.top + bubbleWave);
    return switch (edge) {
      BubbleEdge.left => Offset(area.left - off, down),
      BubbleEdge.right => Offset(area.right - bubbleSize + off, down),
      BubbleEdge.top => Offset(along.dx, area.top - off),
    };
  }

  /// The edge of [area] nearest to [point].
  @visibleForTesting
  static BubbleEdge nearestEdge(Rect area, Offset point) {
    final left = point.dx - area.left;
    final right = area.right - point.dx;
    final top = point.dy - area.top;
    if (top < left && top < right) return BubbleEdge.top;
    return left < right ? BubbleEdge.left : BubbleEdge.right;
  }

  /// [at] moved so a [side] square there stays inside [area], a little off
  /// its edges.
  static Offset _inside(Rect area, Offset at, double side) => Offset(
    at.dx.clamp(area.left + 8, math.max(area.left + 8, area.right - side - 8)),
    at.dy.clamp(area.top + 8, math.max(area.top + 8, area.bottom - side - 8)),
  );

  /// The work area (the screen without the taskbar) of the screen with
  /// [point] (null: the window's center).
  Future<Rect> _workArea(Offset? point) async {
    point ??= (await windowManager.getBounds()).center;
    final displays = await screenRetriever.getAllDisplays();
    Rect areaOf(Display d) =>
        (d.visiblePosition ?? Offset.zero) & (d.visibleSize ?? d.size);
    for (final d in displays) {
      if (areaOf(d).contains(point)) return areaOf(d);
    }
    // Off every screen (between two): the nearest one.
    displays.sort(
      (a, b) => (areaOf(a).center - point!).distance.compareTo(
        (areaOf(b).center - point).distance,
      ),
    );
    return displays.isEmpty
        ? const Rect.fromLTWH(0, 0, 1280, 720)
        : areaOf(displays.first);
  }

  /// Leaving the full window for the miniplayer or the bubble: how it was,
  /// to go back to it.
  Future<void> _leaveFull() async {
    if (isFullScreen.value) await setFullScreen(false);
    _wasMaximized = await windowManager.isMaximized();
    if (_wasMaximized) await windowManager.unmaximize();
    _fullBounds = await windowManager.getBounds();
  }

  /// Where the miniplayer was, at the size it has now: resized beside the
  /// bubble meanwhile, or with its screen gone, it still has to fit on one.
  Future<Rect?> _miniAgain() async {
    final was = _miniBounds;
    if (was == null) return null;
    final area = await _workArea(was.center);
    if (was.width == _miniSide && area.contains(was.center)) return was;
    return _inside(area, was.topLeft, _miniSide) & Size.square(_miniSide);
  }

  /// The window as the miniplayer, at [at] (null: the screen's bottom right
  /// corner).
  Future<void> _miniWindow(Rect? at) async {
    await windowManager.setTitleBarStyle(
      TitleBarStyle.hidden,
      windowButtonVisibility: false,
    );
    // Dragged to the screen's edge, Windows would resize it to fill a half.
    await windowManager.setMaximizable(false);
    await windowManager.setMinimumSize(miniMinimum);
    await windowManager.setMaximumSize(miniMaximum);
    await windowManager.setAlwaysOnTop(true);
    if (at != null) {
      await windowManager.setBounds(at);
    } else {
      await windowManager.setSize(Size.square(_miniSide));
      await windowManager.setAlignment(Alignment.bottomRight);
    }
    await windowManager.setAspectRatio(1);
  }

  /// From the miniplayer back to the full window, as it was.
  Future<void> _backToFull() async {
    await windowManager.setAspectRatio(0); // none
    await windowManager.setAlwaysOnTop(false);
    // There's no "no maximum": one no screen reaches.
    await windowManager.setMaximumSize(const Size(100000, 100000));
    await _titleBar();
    await windowManager.setMaximizable(true);
    final full = _fullBounds;
    if (full != null) await windowManager.setBounds(full);
    if (_wasMaximized) await windowManager.maximize();
    await _applyMinimumSize();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    // The miniplayer and the bubble have their own keys.
    if (isMini.value || isBubble.value) return false;
    if (event.logicalKey == LogicalKeyboardKey.f11) {
      toggleFullScreen();
      return true;
    }
    // Only claim Esc while fullscreen, so dialogs/menus keep using it.
    if (event.logicalKey == LogicalKeyboardKey.escape && isFullScreen.value) {
      setFullScreen(false);
      return true;
    }
    return false;
  }

  /// The bubble was dragged: it sticks to the nearest edge (left, right or
  /// top) of the screen it was left on, there. Where the mouse left it:
  /// Windows can push the window, larger, back into the screen.
  @override
  void onWindowMoved() {
    if (!isBubble.value) {
      unawaited(_keepMiniHere());
      return;
    }
    bubblePressed();
    final grab = _grab;
    unawaited(() async {
      try {
        final now = bubble.value;
        final at =
            (grab != null
                ? await screenRetriever.getCursorScreenPoint() - grab
                : (await windowManager.getBounds()).topLeft +
                      now.circle.topLeft) &
            now.circle.size;
        final area = await _workArea(at.center);
        _bubbleArea = area;
        _bubbleAt = at.topLeft;
        bubble.value = (
          edge: nearestEdge(area, at.center),
          out: true,
          peek: false,
          circle: now.circle,
          mini: now.mini,
        );
        unawaited(
          _settings?.setBubblePlace([at.left, at.top], bubble.value.edge.name),
        );
        await _placeBubble(out: true); // the mouse just let it go
        _dropped();
      } catch (e) {
        logW('[AppWindow] bubble: $e');
      }
    }());
  }

  @override
  void onWindowResized() => unawaited(_keepMiniHere());

  /// The miniplayer was moved or resized: kept at once, the app may be
  /// closed from it.
  Future<void> _keepMiniHere() async {
    if (!isMini.value || _changing) return;
    try {
      final at = await windowManager.getBounds();
      if (isMini.value && !_changing) _keepMini(at);
    } catch (e) {
      logW('[AppWindow] miniplayer: $e');
    }
  }

  @override
  void onWindowMaximize() => isMaximized.value = true;

  @override
  void onWindowUnmaximize() => isMaximized.value = false;

  @override
  void onWindowEnterFullScreen() => isFullScreen.value = true;

  @override
  void onWindowLeaveFullScreen() {
    isFullScreen.value = false;
    // In case it started fullscreen, when the frame couldn't be measured.
    _applyMinimumSize();
  }
}

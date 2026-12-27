import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/language.dart';
import '../../core/platform/app_window.dart';
import '../../core/ui/character.dart';
import '../../features/player/state/player_state.model.dart';
import 'mini_player.dart';

/// The bubble (desktop): the window shrunk to the app's character at a
/// screen's edge, on top of the other windows. The mouse resting on it, or
/// a click, shows the miniplayer beside it; the bubble stays under the
/// mouse, so it can always be dragged, and let go, it sticks to the nearest
/// edge.
/// No cover nor buttons on the bubble itself on purpose: at this size they
/// only got in the way.
class Bubble extends StatelessWidget {
  const Bubble({super.key});

  @override
  Widget build(BuildContext context) {
    final playing = context.select<PlayerStateModel, bool>((p) => p.isPlaying);
    return ValueListenableBuilder(
      valueListenable: AppWindow.instance.bubble,
      builder: (context, at, _) => ListenableBuilder(
        listenable: Listenable.merge([
          AppWindow.instance.bubbleCalls,
          AppWindow.instance.bubbleSongs,
        ]),
        builder: (context, _) => BubbleView(
          at: at,
          playing: playing,
          alive: playing && !MediaQuery.disableAnimationsOf(context),
          calls: AppWindow.instance.bubbleCalls.value,
          songs: AppWindow.instance.bubbleSongs.value,
        ),
      ),
    );
  }
}

/// The bubble as it is [at] an edge, in its window.
class BubbleView extends StatelessWidget {
  const BubbleView({
    super.key,
    required this.at,
    this.playing = true,
    this.alive = false,
    this.calls = 0,
    this.songs = 0,
  });

  final BubbleState at;

  /// Paused, it sleeps.
  final bool playing;

  /// Its wave moves, and it blinks.
  final bool alive;

  /// It hops each time one grows (see [AppWindow.bubbleCalls] and, a smaller
  /// hop, [AppWindow.bubbleSongs]).
  final int calls;
  final int songs;

  @override
  Widget build(BuildContext context) {
    final all = at.circle.expandToInclude(
      AppWindow.wavePlace(at.edge, at.circle),
    );
    return Stack(
      children: [
        if (at.peek) ...[
          Positioned.fromRect(rect: at.mini, child: const _Peek()),
          Positioned.fromRect(
            rect: at.mini,
            child: _Resizer(at: at),
          ),
        ],
        Positioned.fromRect(
          rect: all,
          child: _Hop(
            calls: calls,
            songs: songs,
            towards: AppWindow.inwards(at.edge),
            child: _Character(
              pose: bubblePose(at, playing: playing),
              alive: alive,
              head: at.circle.center - all.topLeft,
            ),
          ),
        ),
      ],
    );
  }
}

/// The character [at] an edge. Its wave is up while music plays, and lies
/// down paused. Tucked, it holds on to the edge and looks at the screen, or
/// sleeps if paused; at the top it hangs upside down, but for its eyes. All of
/// it out, its eyes open wide; with the miniplayer, it looks at it.
@visibleForTesting
CharacterPose bubblePose(BubbleState at, {required bool playing}) {
  // Towards the middle of the screen.
  final inside = at.edge == BubbleEdge.left ? 1.0 : -1.0;
  // The screen's edge, from the center of the head.
  const edge = 1 - 2 * AppWindow.bubbleTucked;
  final asleep = playing ? 0.0 : 1.0;
  final wave = 1 - asleep;
  if (at.edge == BubbleEdge.top) {
    const shine = 0.66;
    const hands = (Offset(-0.74, -edge + 0.08), Offset(0.74, -edge + 0.08));
    return at.out
        ? CharacterPose(
            eyes: Offset(0, at.peek ? 0.24 : -0.04),
            wide: at.peek ? 0 : 1,
            wave: wave,
            lean: math.pi,
            shine: shine,
            hands: hands,
          )
        : CharacterPose(
            eyes: const Offset(0, 0.32),
            asleep: asleep,
            wave: wave,
            lean: math.pi,
            shine: shine,
            hands: hands,
            grip: 1,
          );
  }
  // The tallest of its wave away from the edge, where it shows.
  final mirrored = at.edge == BubbleEdge.left;
  // Where the light doesn't touch the eyes when they look aside.
  const clear = -2.2;
  final hands = (
    Offset(-inside * (edge - 0.06), -0.62),
    Offset(-inside * (edge - 0.06), 0.66),
  );
  if (at.out) {
    return CharacterPose(
      eyes: Offset(at.peek ? 0.3 * inside : 0, -0.04),
      wide: at.peek ? 0 : 1,
      wave: wave,
      mirrored: mirrored,
      shine: at.peek ? clear : -2.48,
      hands: hands,
    );
  }
  return CharacterPose(
    eyes: Offset(0.42 * inside, playing ? -0.04 : 0.02),
    asleep: asleep,
    wave: wave,
    lean: playing ? -0.35 : -0.45,
    mirrored: mirrored,
    shine: clear,
    hands: hands,
    grip: 1,
  );
}

/// Two hops [towards] the inside of the screen, the second smaller, each
/// time [calls] grows; shorter ones, for [songs].
class _Hop extends StatefulWidget {
  const _Hop({
    required this.calls,
    required this.songs,
    required this.towards,
    required this.child,
  });

  final int calls;
  final int songs;
  final Offset towards;
  final Widget child;

  @override
  State<_Hop> createState() => _HopState();
}

class _HopState extends State<_Hop> with SingleTickerProviderStateMixin {
  late final _hop = AnimationController(
    vsync: this,
    duration: AppWindow.bubbleHop,
    value: 1, // done
  );
  double _reach = 0;

  @override
  void didUpdateWidget(_Hop old) {
    super.didUpdateWidget(old);
    final called = widget.calls > old.calls;
    if (!called && widget.songs <= old.songs) return;
    _reach = called ? AppWindow.bubbleHopReach : AppWindow.bubbleSongReach;
    _hop.forward(from: 0);
  }

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  static double _height(double t) => t >= 1
      ? 0
      : t < 0.55
      ? math.sin(math.pi * t / 0.55)
      : 0.45 * math.sin(math.pi * (t - 0.55) / 0.45);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _hop,
    builder: (_, child) => Transform.translate(
      offset: widget.towards * (_reach * _height(_hop.value)),
      child: child,
    ),
    child: widget.child,
  );
}

/// Moves the character while music plays ([on]): a few times a second, not at
/// each frame of the screen, which would cost several times more for
/// something this small and slow. Over a game or a video on the whole
/// screen, still: the processor is theirs.
class _Life extends StatefulWidget {
  const _Life({required this.on, required this.builder});

  final bool on;
  final Widget Function(ValueListenable<CharacterMotion> motion) builder;

  @override
  State<_Life> createState() => _LifeState();
}

class _LifeState extends State<_Life> {
  static const _step = Duration(milliseconds: 66);
  static const _lookEvery = Duration(seconds: 2);

  /// Closing, closed and opening, a step each.
  static const _blink = [0.5, 1.0, 0.5];

  final _motion = ValueNotifier(const CharacterMotion());
  final _random = math.Random();
  Timer? _steps;
  Timer? _looks;
  int _count = 0;
  int _blinkAt = 0;

  @override
  void initState() {
    super.initState();
    if (widget.on) _start();
  }

  @override
  void didUpdateWidget(_Life old) {
    super.didUpdateWidget(old);
    if (widget.on == old.on) return;
    widget.on ? _start() : _stop();
  }

  void _start() {
    _looks = Timer.periodic(_lookEvery, (_) => _look());
    _move();
    unawaited(_look());
  }

  void _stop() {
    _looks?.cancel();
    _looks = null;
    _rest();
  }

  Future<void> _look() async {
    bool covered;
    try {
      covered = await AppWindow.instance.covered();
    } catch (_) {
      covered = false;
    }
    if (!mounted || _looks == null) return;
    covered ? _rest() : _move();
  }

  void _move() {
    if (_steps != null) return;
    _blinkAt = _count + _untilBlink();
    _steps = Timer.periodic(_step, (_) => _next());
  }

  /// Stays as it is, with its eyes open.
  void _rest() {
    _steps?.cancel();
    _steps = null;
    _motion.value = CharacterMotion(peaks: _motion.value.peaks);
  }

  /// Between 3 and 8 seconds.
  int _untilBlink() => 45 + _random.nextInt(75);

  void _next() {
    _count++;
    final blinking = _count - _blinkAt;
    if (blinking >= _blink.length) _blinkAt = _count + _untilBlink();
    _motion.value = CharacterMotion.at(
      _count * _step.inMilliseconds / 1000,
      blink: blinking >= 0 && blinking < _blink.length ? _blink[blinking] : 0,
    );
  }

  @override
  void dispose() {
    _steps?.cancel();
    _looks?.cancel();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_motion);
}

/// The character, which the mouse opens the miniplayer with and drags.
class _Character extends StatelessWidget {
  const _Character({
    required this.pose,
    required this.head,
    required this.alive,
  });

  final CharacterPose pose;

  /// See [_Life].
  final bool alive;

  /// The middle of its head.
  final Offset head;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: tr.showMiniplayer,
    child: MouseRegion(
      onEnter: (_) => AppWindow.instance.bubbleHovered(true),
      onExit: (_) => AppWindow.instance.bubbleHovered(false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        // The corners around it too: no dead spots at the edge.
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => AppWindow.instance.bubblePressed(),
        onTap: AppWindow.instance.bubbleClicked,
        onPanStart: (_) => AppWindow.instance.dragBubble(),
        child: _Life(
          on: alive,
          builder: (motion) => TweenAnimationBuilder<CharacterPose>(
            tween: CharacterPoseTween(end: pose),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            builder: (_, pose, _) => RepaintBoundary(
              child: ValueListenableBuilder(
                valueListenable: motion,
                builder: (_, motion, _) => CustomPaint(
                  size: Size.infinite,
                  painter: CharacterPainter(
                    pose: pose.moved(motion),
                    center: head,
                    // Off the window's border, so its edge stays smooth.
                    radius: AppWindow.bubbleSize / 2 - 0.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The miniplayer beside the bubble.
class _Peek extends StatelessWidget {
  const _Peek();

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 120),
    builder: (_, shown, child) => Opacity(opacity: shown, child: child),
    child: Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12)),
      // Outlined: over a dark window it would get lost.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24),
      ),
      // Its tooltips stay inside it: past its border the window is cut.
      child: Overlay.wrap(child: const MiniPlayer(peek: true)),
    ),
  );
}

/// The borders of the miniplayer, but the one next to the bubble: dragged, or
/// by the corners away from it, they resize it (always square), as a
/// window's. It stays beside the bubble meanwhile, so dragging one side moves
/// the opposite one too.
class _Resizer extends StatefulWidget {
  const _Resizer({required this.at});

  final BubbleState at;

  @override
  State<_Resizer> createState() => _ResizerState();
}

class _ResizerState extends State<_Resizer> {
  static const double _border = 8;
  static const double _corner = 18;

  /// How wide the drag asks for; it may be more, or less, than it can be.
  double _side = 0;

  Widget _grip(Alignment grip) => MouseRegion(
    cursor: switch (grip) {
      _ when grip.x == 0 => SystemMouseCursors.resizeUpDown,
      _ when grip.y == 0 => SystemMouseCursors.resizeLeftRight,
      _ when grip.x == grip.y => SystemMouseCursors.resizeUpLeftDownRight,
      _ => SystemMouseCursors.resizeUpRightDownLeft,
    },
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onPanStart: (_) {
        _side = widget.at.mini.width;
        AppWindow.instance.startPeekResize();
      },
      onPanUpdate: (d) {
        final moves = AppWindow.gripMoves(widget.at, grip);
        _side +=
            (d.delta.dx * moves.dx + d.delta.dy * moves.dy) /
            moves.distanceSquared;
        AppWindow.instance.resizePeek(_side);
      },
      onPanEnd: (_) => AppWindow.instance.endPeekResize(),
      onPanCancel: AppWindow.instance.endPeekResize,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final next = switch (widget.at.edge) {
      BubbleEdge.left => Alignment.centerLeft,
      BubbleEdge.right => Alignment.centerRight,
      BubbleEdge.top => Alignment.topCenter,
    };
    const sides = [
      Alignment.topCenter,
      Alignment.centerLeft,
      Alignment.centerRight,
      Alignment.bottomCenter,
    ];
    const corners = [
      Alignment.topLeft,
      Alignment.topRight,
      Alignment.bottomLeft,
      Alignment.bottomRight,
    ];
    return Stack(
      children: [
        for (final side in sides)
          if (side != next)
            Align(
              alignment: side,
              child: SizedBox(
                width: side.x == 0 ? double.infinity : _border,
                height: side.y == 0 ? double.infinity : _border,
                child: _grip(side),
              ),
            ),
        for (final corner in corners)
          if (corner.x != next.x || next.x == 0)
            if (corner.y != next.y || next.y == 0)
              Align(
                alignment: corner,
                child: SizedBox.square(
                  dimension: _corner,
                  child: _grip(corner),
                ),
              ),
      ],
    );
  }
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../state/lyrics_model.dart';
import '../state/player_state.model.dart';

/// Synced lyrics, the one view for every place they show: the desktop
/// artwork pane, the phone's full-screen lyrics and the phone player in
/// landscape. The line being sung grows and brightens; tapping a line
/// jumps there.
///
/// Every line is laid out at the size of the line being sung and drawn
/// scaled down, so growing never moves a word to another row and the
/// letters glide instead of stepping from one font size to the next.
class LyricsView extends StatefulWidget {
  const LyricsView({
    super.key,
    required this.fg,
    required this.accent,
    this.dim = (past: 0.45, next: 0.55),
    this.sizes,
    this.phone = false,
    this.padding,
    this.fade,
  });

  /// Color of the lines not being sung (dimmed by [dim]).
  final Color fg;

  /// The line being sung (and a hovered one).
  final Color accent;

  /// Opacity of [fg] for the lines already sung and those to come.
  final ({double past, double next}) dim;

  /// Font sizes; null = by the width ([sizesFor]).
  final ({double active, double inactive})? sizes;

  /// Phone behaviour: the lyrics follow the song unless the user scrolled
  /// a moment ago, a pause is a short gap, no scrollbar and no hover.
  /// Otherwise (desktop) they follow only while the line being sung is in
  /// view and below the middle, and a jump in the song always shows it.
  final bool phone;

  /// Around the lines; null = a column of at most 900 centered, with a
  /// quarter of the height above and below.
  final EdgeInsets? padding;

  /// The lines fade into this color at the top and bottom; null = no fade.
  final Color? fade;

  /// Desktop font sizes by the available width [w].
  static ({double active, double inactive}) sizesFor(double w) {
    if (w >= 1500) return (active: 54, inactive: 46);
    if (w >= 1200) return (active: 48, inactive: 40);
    if (w >= 700) return (active: 44, inactive: 36);
    if (w >= 500) return (active: 34, inactive: 28);
    return (active: 26, inactive: 20);
  }

  /// How fast the list scrolls to the line being sung and the line grows
  /// (and the last one shrinks back): a spring with no bounce, so a line
  /// that arrives mid-move carries the speed on instead of stopping and
  /// starting again. Higher is quicker; at 8 it's ~95% there in 0.6 s.
  static const double springRate = 8;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

/// One step of a spring with no bounce (critically damped) pulling toward
/// 0: the [offset] from its target and its [velocity] after [dt] seconds.
/// Exact, so a slow frame never makes it overshoot.
({double offset, double velocity}) _springStep(
  double offset,
  double velocity,
  double dt,
) {
  const w = LyricsView.springRate;
  final decay = math.exp(-w * dt);
  final a = velocity + w * offset;
  return (
    offset: (offset + a * dt) * decay,
    velocity: (velocity - w * a * dt) * decay,
  );
}

/// Seconds between two ticks, capped so a stalled frame doesn't jump.
double _secondsBetween(Duration from, Duration to) =>
    ((to - from).inMicroseconds / 1e6).clamp(0.0, 0.05);

class _LyricsViewState extends State<LyricsView>
    with SingleTickerProviderStateMixin {
  /// On the phone, after the user scrolls the lyrics stop following the
  /// song this long.
  static const _manualHold = Duration(seconds: 4);

  /// The list keeps following at least this long after a new line, while
  /// the lines finish growing and shrinking under it.
  static const _settle = Duration(milliseconds: 900);

  final _controller = ScrollController(keepScrollOffset: false);
  List<GlobalKey> _keys = [];
  List<LyricLine>? _lastLines;
  List<String>? _lastTranslation;
  int _lastScrolledIndex = -2;
  bool _firstScroll = true;
  int _lastSeekCount = 0;
  DateTime _lastManualScroll = DateTime(0);

  // The list follows the line [_followIdx] on a spring, frame by frame.
  // Its target is where that line will sit once every line has finished
  // growing or shrinking, measured again on every frame. Aiming at where it
  // is mid-grow instead would chase a moving target: the list would lag,
  // then overshoot and settle back down.
  late final Ticker _ticker = createTicker(_tick);
  int _followIdx = -1;
  double _velocity = 0;
  double? _lastSet;
  Duration _lastTick = Duration.zero;
  Duration _following = Duration.zero;

  /// Where the line being sung settles in the viewport (0 = top).
  double get _alignment => widget.phone ? 0.42 : 0.5;

  /// The scroll offset that puts line [idx] at [_alignment] once the lines
  /// settle; null if it isn't laid out.
  ({double target, double unclamped})? _offsetFor(int idx) {
    if (idx < 0 || idx >= _keys.length) return null;
    final box = _keys[idx].currentContext?.findRenderObject();
    if (box == null || !_controller.hasClients) return null;
    final pos = _controller.position;
    // How much each line still has to grow (+) or shrink (-): the ones above
    // push it down, all of them change how far the list can go, and its own
    // takes from the room around it.
    var above = 0.0, all = 0.0, own = 0.0;
    for (var i = 0; i < _keys.length; i++) {
      final line = _keys[i].currentState as _LineState?;
      final d = line?.toSettle ?? 0;
      if (d == 0) continue;
      all += d;
      if (i < idx) above += d;
      if (i == idx) own = d;
    }
    final unclamped =
        RenderAbstractViewport.of(
          box,
        ).getOffsetToReveal(box, _alignment).offset +
        above +
        own * _alignment;
    return (
      target: unclamped.clamp(
        pos.minScrollExtent,
        math.max(pos.minScrollExtent, pos.maxScrollExtent + all),
      ),
      unclamped: unclamped,
    );
  }

  /// Glides the list to line [idx]; if it was already moving it turns
  /// toward the new line keeping its speed.
  void _follow(int idx) {
    if (!_controller.hasClients) return;
    _followIdx = idx;
    _following = Duration.zero;
    if (_ticker.isActive) return;
    _velocity = 0;
    _lastSet = _controller.position.pixels;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  void _stopFollowing() {
    if (_ticker.isActive) _ticker.stop();
    _velocity = 0;
  }

  void _tick(Duration elapsed) {
    final dt = _secondsBetween(_lastTick, elapsed);
    _following += elapsed - _lastTick;
    _lastTick = elapsed;
    if (!_controller.hasClients) return _stopFollowing();
    final pos = _controller.position;
    // Something else moved the list (the user): let go.
    if (_lastSet != null && (pos.pixels - _lastSet!).abs() > 1) {
      return _stopFollowing();
    }
    final o = _offsetFor(_followIdx);
    if (o == null) return _stopFollowing();

    final s = _springStep(pos.pixels - o.target, _velocity, dt);
    _velocity = s.velocity;
    final next = (o.target + s.offset).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    if (next != pos.pixels) _controller.jumpTo(next);
    _lastSet = pos.pixels;

    if (_following >= _settle && s.offset.abs() < 0.5 && s.velocity.abs() < 5) {
      _stopFollowing();
    }
  }

  /// Phone: right before the list is first painted, puts it at the line
  /// being sung, so it never shows the top of the song for a frame.
  void _placeFirst() {
    if (!_firstScroll || !_controller.hasClients) return;
    final o = _offsetFor(_lastScrolledIndex);
    if (o != null) _controller.position.correctPixels(o.target);
  }

  void _onActiveIndex(int idx, {required bool seeked}) {
    // Before the singing starts the phone shows the first line.
    if (widget.phone && idx < 0) idx = 0;
    if (idx < 0 || (idx == _lastScrolledIndex && !seeked)) return;
    _lastScrolledIndex = idx;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final o = _offsetFor(idx);
      if (o == null) return;
      if (_firstScroll) {
        _firstScroll = false;
        _stopFollowing();
        _controller.jumpTo(o.target);
        return;
      }
      if (widget.phone) {
        final held = DateTime.now().difference(_lastManualScroll) < _manualHold;
        if (!held) _follow(idx);
        return;
      }
      // Desktop: on a jump in the song, or while it's already following;
      // otherwise only while the line is in view and below the middle (if
      // not, the user is reading elsewhere).
      if (seeked || _ticker.isActive) {
        _follow(idx);
        return;
      }
      final pos = _controller.position;
      final below = o.unclamped - pos.pixels;
      if (below <= 0 || below > pos.viewportDimension / 2) return;
      _follow(idx);
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lyrics = context.watch<LyricsModel>();

    if (!identical(lyrics.lines, _lastLines)) {
      _lastLines = lyrics.lines;
      _keys = List.generate(lyrics.lines.length, (_) => GlobalKey());
      _firstScroll = true;
      _lastScrolledIndex = -2;
      _lastSeekCount = lyrics.seekCount;
      _lastTranslation = lyrics.translation;
    }
    // The translation came or went: the lines moved, so the one being sung
    // is brought back into place.
    final moved =
        lyrics.synced && !identical(lyrics.translation, _lastTranslation);
    _lastTranslation = lyrics.translation;
    final seeked = moved || lyrics.seekCount != _lastSeekCount;
    _lastSeekCount = lyrics.seekCount;
    _onActiveIndex(lyrics.currentIndex, seeked: seeked);

    if (lyrics.status == LyricsStatus.loading) {
      return Center(
        child: CircularProgressIndicator(color: widget.fg, strokeWidth: 2),
      );
    }

    if (lyrics.status == LyricsStatus.notFound ||
        lyrics.status == LyricsStatus.error) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons300.micVocal,
              color: widget.fg,
              size: AppIconSize.artLarge,
            ),
            const SizedBox(height: 12),
            Text(
              tr.lyricsNotAvailable,
              style: TextStyle(color: widget.fg, fontSize: AppTextSize.body),
            ),
          ],
        ),
      );
    }

    if (lyrics.lines.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final sizes = widget.sizes ?? LyricsView.sizesFor(constraints.maxWidth);
        final padding =
            widget.padding ??
            EdgeInsets.symmetric(
              horizontal: ((constraints.maxWidth - 900) / 2).clamp(
                32.0,
                double.infinity,
              ),
              vertical: constraints.maxHeight * 0.25,
            );
        Widget list = SingleChildScrollView(
          controller: _controller,
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final note in [
                if (!lyrics.synced) tr.lyricsNotSynced,
                if (lyrics.translation != null) tr.automaticTranslation,
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    note,
                    style: TextStyle(
                      color: widget.fg.withValues(alpha: widget.dim.next),
                      fontSize: AppTextSize.meta,
                    ),
                  ),
                ),
              for (var i = 0; i < lyrics.lines.length; i++)
                _Line(
                  key: _keys[i],
                  text: lyrics.lines[i].text,
                  translation: lyrics.translation?[i] ?? '',
                  current: i == lyrics.currentIndex,
                  active: sizes.active,
                  inactive: sizes.inactive,
                  activeColor: widget.accent,
                  // Plain lyrics: all of it to read, nothing sung.
                  restColor: lyrics.synced
                      ? widget.fg.withValues(
                          alpha: i < lyrics.currentIndex
                              ? widget.dim.past
                              : widget.dim.next,
                        )
                      : widget.fg,
                  phone: widget.phone,
                  onTap: !lyrics.synced
                      ? null
                      : () {
                          _lastManualScroll = DateTime(0);
                          _lastScrolledIndex = i;
                          _follow(i);
                          context.read<PlayerStateModel>().seek(
                            lyrics.lines[i].time,
                          );
                        },
                ),
            ],
          ),
        );

        if (widget.phone) {
          list = NotificationListener<UserScrollNotification>(
            onNotification: (n) {
              // The list going idle isn't the user scrolling.
              if (n.direction != ScrollDirection.idle) {
                _lastManualScroll = DateTime.now();
              }
              return false;
            },
            child: _BeforePaint(callback: _placeFirst, child: list),
          );
        } else {
          list = RawScrollbar(
            controller: _controller,
            thumbVisibility: true,
            thickness: 6,
            radius: const Radius.circular(3),
            thumbColor: widget.fg.withValues(alpha: 0.35),
            crossAxisMargin: 4,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
              child: list,
            ),
          );
        }

        final fade = widget.fade;
        return Stack(
          children: [
            Positioned.fill(child: list),
            if (fade != null) ...[
              for (final top in [true, false])
                _Fade(
                  color: fade,
                  top: top,
                  // In a short view, less: the lines next to the one being
                  // sung stay readable.
                  height: math.min(72, constraints.maxHeight * 0.2),
                ),
            ],
            if (kDebugMode && widget.sizes == null)
              Positioned(
                top: 8,
                left: 8,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        'w ${constraints.maxWidth.round()} · '
                        '${sizes.active.round()}/${sizes.inactive.round()}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Runs [callback] before painting [child]: everything is laid out, so it
/// can measure, and can still change what doesn't need a layout.
class _BeforePaint extends SingleChildRenderObjectWidget {
  const _BeforePaint({required this.callback, required super.child});

  final VoidCallback callback;

  @override
  _RenderBeforePaint createRenderObject(BuildContext context) =>
      _RenderBeforePaint(callback);

  @override
  void updateRenderObject(BuildContext context, _RenderBeforePaint object) =>
      object.callback = callback;
}

class _RenderBeforePaint extends RenderProxyBox {
  _RenderBeforePaint(this.callback);

  VoidCallback callback;

  @override
  void paint(PaintingContext context, Offset offset) {
    callback();
    super.paint(context, offset);
  }
}

/// The lines fading into [color] at the top or the bottom.
class _Fade extends StatelessWidget {
  const _Fade({required this.color, required this.top, required this.height});

  final Color color;
  final bool top;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top ? 0 : null,
      bottom: top ? null : 0,
      left: 0,
      right: 0,
      height: height,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: top ? Alignment.topCenter : Alignment.bottomCenter,
              end: top ? Alignment.bottomCenter : Alignment.topCenter,
              colors: [color, color.withValues(alpha: 0)],
            ),
          ),
        ),
      ),
    );
  }
}

/// One line. The line being sung grows (size and room around it) as it
/// moves into place, and shrinks back as it moves on, on the same spring
/// as the list.
class _Line extends StatefulWidget {
  const _Line({
    super.key,
    required this.text,
    required this.translation,
    required this.current,
    required this.active,
    required this.inactive,
    required this.activeColor,
    required this.restColor,
    required this.phone,
    required this.onTap,
  });

  final String text;

  /// Under the text, smaller and dimmer; empty = none.
  final String translation;
  final bool current;
  final double active;
  final double inactive;
  final Color activeColor;
  final Color restColor;
  final bool phone;

  /// Seeks to the line; null for plain lyrics (no times).
  final VoidCallback? onTap;

  /// Room under every line, and what the line being sung gains above and
  /// below, in proportion to the font (8 and 14 px at 21 / 24).
  static const double _gapEm = 8 / 21;
  static const double _growEm = 14 / 24;

  /// The translation's size and opacity next to the line's.
  static const double _translationEm = 0.62;
  static const double _translationDim = 0.75;

  @override
  State<_Line> createState() => _LineState();
}

class _LineState extends State<_Line> with SingleTickerProviderStateMixin {
  bool _hovered = false;

  /// 0 = resting, 1 = the line being sung.
  late double _t = widget.current ? 1 : 0;

  /// [_t] as last built (and so laid out).
  late double _builtT = _t;

  /// The room under the line; more with a translation, so each one reads
  /// with its own line.
  double get _gap =>
      widget.inactive * _Line._gapEm * (widget.translation.isEmpty ? 1 : 1.75);

  /// How much taller (+) or shorter (-) this line will be once it's done
  /// growing or shrinking. Its height is linear in t: the text laid out at
  /// the full size times the scale, plus the room around it.
  double get toSettle {
    final target = widget.current ? 1.0 : 0.0;
    final t = _builtT;
    if (t == target || (widget.phone && widget.text.trim().isEmpty)) return 0;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return 0;
    final grow = widget.active * _Line._growEm;
    final gap = _gap;
    final rest = widget.inactive / widget.active;
    final text =
        (box.size.height - gap - 2 * grow * t) / lerpDouble(rest, 1, t)!;
    return (target - t) * (text * (1 - rest) + 2 * grow);
  }

  double _velocity = 0;
  Duration _lastTick = Duration.zero;
  late final Ticker _ticker = createTicker(_tick);

  @override
  void didUpdateWidget(_Line old) {
    super.didUpdateWidget(old);
    if (widget.current != old.current && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = _secondsBetween(_lastTick, elapsed);
    _lastTick = elapsed;
    final target = widget.current ? 1.0 : 0.0;
    final s = _springStep(_t - target, _velocity, dt);
    setState(() {
      if (s.offset.abs() < 1e-3 && s.velocity.abs() < 1e-2) {
        _t = target;
        _velocity = 0;
        _ticker.stop();
      } else {
        _t = target + s.offset;
        _velocity = s.velocity;
      }
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gap = _gap;
    final pause = widget.text.trim().isEmpty;
    // On the phone a pause (an empty line in a synced file) is a short gap,
    // and so is a blank line between verses of plain lyrics.
    if (pause && (widget.phone || widget.onTap == null)) {
      return SizedBox(height: gap);
    }
    final tappable = widget.onTap != null;

    final t = _builtT = _t.clamp(0.0, 1.0);
    final grow = widget.active * _Line._growEm;
    final scale = lerpDouble(widget.inactive / widget.active, 1, t)!;
    final color = _hovered
        ? widget.activeColor
        : Color.lerp(widget.restColor, widget.activeColor, t)!;
    return MouseRegion(
      cursor: tappable ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = tappable),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: EdgeInsets.only(top: grow * t, bottom: gap + grow * t),
          // Laid out at the full size and drawn scaled: it takes the
          // scaled height, and the words never change rows.
          child: Align(
            alignment: Alignment.topLeft,
            heightFactor: scale,
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.topLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pause ? '♪' : widget.text,
                    style: LyricsText.style.copyWith(
                      fontSize: widget.active,
                      height: 1.25,
                      letterSpacing: 0,
                      // Flutter can't offset underlines, so on desktop the
                      // glyphs are a shadow shifted up while the real text
                      // stays transparent: the hover underline gets some
                      // breathing room.
                      color: widget.phone ? color : Colors.transparent,
                      shadows: !widget.phone
                          ? [
                              Shadow(
                                color: color,
                                offset: Offset(0, -widget.active * 0.08),
                              ),
                            ]
                          : null,
                      decoration: _hovered
                          ? TextDecoration.underline
                          : TextDecoration.none,
                      decorationColor: color,
                      decorationThickness: 2.0,
                    ),
                  ),
                  if (!pause && widget.translation.isNotEmpty)
                    Text(
                      widget.translation,
                      style: LyricsText.style.copyWith(
                        fontSize: widget.active * _Line._translationEm,
                        height: 1.3,
                        letterSpacing: 0,
                        color: color.withValues(
                          alpha: color.a * _Line._translationDim,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

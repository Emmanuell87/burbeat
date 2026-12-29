// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:flutter/material.dart';

/// Single-line text that, when it doesn't fit, reveals the rest by itself:
///
/// 1. rests at the start for [pause];
/// 2. slides left only as far as needed to show the end ([speed] px/s);
/// 3. rests at the end for [endPause];
/// 4. fades out, jumps back to the start and fades in ([fadeDuration]);
/// 5. repeats.
///
/// It never moves backwards and never shows the text twice. Text that fits
/// is shown still. Changing [text] restarts from the beginning.
class MarqueeText extends StatefulWidget {
  const MarqueeText(
    this.text, {
    super.key,
    this.style,
    this.pause = const Duration(seconds: 3),
    this.endPause = const Duration(milliseconds: 1500),
    this.fadeDuration = const Duration(milliseconds: 300),
    this.speed = 15,
    this.fadeWidth = 12,
  });

  final String text;
  final TextStyle? style;

  /// Rest at the start before each pass.
  final Duration pause;

  /// Rest at the end before fading back to the start.
  final Duration endPause;

  /// Duration of each half (out, in) of the fade back to the start.
  final Duration fadeDuration;

  /// Scroll speed in logical px per second.
  final double speed;

  /// Width of the faded edges while overflowing.
  final double fadeWidth;

  @override
  State<MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<MarqueeText>
    with TickerProviderStateMixin {
  late final AnimationController _scroll = AnimationController(vsync: this);
  late final AnimationController _opacity = AnimationController(
    vsync: this,
    value: 1,
  );

  /// Distance to slide so the last character clears the right fade.
  double _travel = 0;
  bool _overflowing = false;

  /// Bumped to cancel the running cycle (new text, fits, disposed).
  int _cycleId = 0;
  bool _cycling = false;

  // Cancellable pause (Future.delayed can't be cancelled and would outlive
  // the widget).
  Timer? _pauseTimer;
  Completer<bool>? _pauseDone;

  /// Completes with true after [d], or false if cancelled first.
  Future<bool> _wait(Duration d) {
    final done = Completer<bool>();
    _pauseDone = done;
    _pauseTimer = Timer(d, () => done.complete(true));
    return done.future;
  }

  void _cancelWait() {
    _pauseTimer?.cancel();
    _pauseTimer = null;
    final done = _pauseDone;
    if (done != null && !done.isCompleted) done.complete(false);
    _pauseDone = null;
  }

  @override
  void didUpdateWidget(covariant MarqueeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || oldWidget.style != widget.style) {
      _reset(); // new text: restart from the beginning
    }
  }

  @override
  void dispose() {
    _cycleId++;
    _cancelWait();
    _scroll.dispose();
    _opacity.dispose();
    super.dispose();
  }

  void _reset() {
    _cycleId++;
    _cancelWait();
    _cycling = false;
    _scroll
      ..stop()
      ..value = 0;
    _opacity
      ..stop()
      ..value = 1;
  }

  Future<void> _runCycle() async {
    final id = _cycleId;
    bool alive() => mounted && id == _cycleId && _overflowing;
    try {
      while (alive()) {
        if (!await _wait(widget.pause) || !alive()) return;

        _scroll.duration = Duration(
          milliseconds: (_travel / widget.speed * 1000).round(),
        );
        await _scroll.forward(from: 0).orCancel;
        if (!alive()) return;

        if (!await _wait(widget.endPause) || !alive()) return;

        _opacity.duration = widget.fadeDuration;
        await _opacity.reverse(from: 1).orCancel;
        if (!alive()) return;
        _scroll.value = 0;
        await _opacity.forward(from: 0).orCancel;
      }
    } on TickerCanceled {
      // Stopped (reset or disposed): nothing to do.
    } finally {
      if (id == _cycleId) _cycling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final textW = painter.width;
        final textH = painter.height;

        final line = Text(
          widget.text,
          style: style,
          maxLines: 1,
          softWrap: false,
        );

        _overflowing = textW > constraints.maxWidth;
        if (!_overflowing) {
          if (_cycling || _scroll.value != 0) {
            // Defer: resetting touches controllers, which notify.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _reset();
            });
          }
          return line;
        }

        _travel = textW - constraints.maxWidth + widget.fadeWidth;
        if (!_cycling) {
          _cycling = true;
          _runCycle();
        }

        return SizedBox(
          width: constraints.maxWidth,
          height: textH,
          child: FadeTransition(
            opacity: _opacity,
            child: AnimatedBuilder(
              animation: _scroll,
              builder: (context, child) {
                // At rest the start is fully visible; the left edge only
                // fades once the text has moved.
                final leftFade = _scroll.value > 0 ? widget.fadeWidth : 0.0;
                return ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => LinearGradient(
                    colors: const [
                      Colors.transparent,
                      Colors.black,
                      Colors.black,
                      Colors.transparent,
                    ],
                    stops: [
                      0,
                      leftFade / rect.width,
                      1 - widget.fadeWidth / rect.width,
                      1,
                    ],
                  ).createShader(rect),
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.centerLeft,
                      minWidth: 0,
                      maxWidth: double.infinity,
                      child: Transform.translate(
                        offset: Offset(-_scroll.value * _travel, 0),
                        child: child,
                      ),
                    ),
                  ),
                );
              },
              child: line,
            ),
          ),
        );
      },
    );
  }
}

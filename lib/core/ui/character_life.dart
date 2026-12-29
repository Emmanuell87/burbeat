// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import 'character.dart';

/// Moves the character while music plays ([on]): a few times a second, not at
/// each frame of the screen, which would cost several times more for
/// something this small and slow. With the app out of sight, or something
/// else [covered] it, still: the processor isn't for this.
class CharacterLife extends StatefulWidget {
  const CharacterLife({
    super.key,
    required this.on,
    this.covered,
    required this.builder,
  });

  final bool on;

  /// Whether something hides it that Flutter doesn't know of (on the PC, a
  /// game or a video on the whole screen), asked now and then.
  final Future<bool> Function()? covered;
  final Widget Function(ValueListenable<CharacterMotion> motion) builder;

  @override
  State<CharacterLife> createState() => _CharacterLifeState();
}

class _CharacterLifeState extends State<CharacterLife> {
  static const _step = Duration(milliseconds: 66);
  static const _lookEvery = Duration(seconds: 2);

  /// Closing, closed and opening, a step each.
  static const _blink = [0.5, 1.0, 0.5];

  final _motion = ValueNotifier(const CharacterMotion());
  final _random = math.Random();
  Timer? _steps;
  Timer? _looks;
  late final AppLifecycleListener _lifecycle;
  bool _visible = true;
  int _count = 0;
  int _blinkAt = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => _see(false),
      onShow: () => _see(true),
    );
    if (widget.on) _start();
  }

  @override
  void didUpdateWidget(CharacterLife old) {
    super.didUpdateWidget(old);
    if (widget.on == old.on) return;
    widget.on ? _start() : _stop();
  }

  void _see(bool visible) {
    _visible = visible;
    if (widget.on) visible ? _start() : _stop();
  }

  void _start() {
    if (!_visible) return;
    if (widget.covered != null) {
      _looks ??= Timer.periodic(_lookEvery, (_) => _look());
      unawaited(_look());
    }
    _move();
  }

  void _stop() {
    _looks?.cancel();
    _looks = null;
    _rest();
  }

  Future<void> _look() async {
    bool covered;
    try {
      covered = await widget.covered!();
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
    _lifecycle.dispose();
    _steps?.cancel();
    _looks?.cancel();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_motion);
}

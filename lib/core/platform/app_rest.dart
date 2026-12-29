// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:flutter/widgets.dart';

/// When a phone's app rests: out of sight and with nothing playing for a
/// while. What it does by itself (asking the PC now and then, waiting for
/// its orders) stops until it's opened or something plays. Android counts
/// what a hidden app works, and closes one that never stops, however little
/// it does; the battery notices too.
class AppRest extends ChangeNotifier with WidgetsBindingObserver {
  AppRest({
    required Listenable player,
    required bool Function() isPlaying,
    this.after = const Duration(minutes: 10),
  }) : _player = player,
       _isPlaying = isPlaying;

  final Listenable _player;
  final bool Function() _isPlaying;

  /// Until then the PC can still find it and play on it.
  final Duration after;

  Timer? _timer;
  Completer<void>? _resting;
  bool _visible = true;

  bool get isResting => _resting != null;

  /// Whether the app is on screen.
  bool get isVisible => _visible;

  /// At once, unless it rests: when it stops resting.
  Future<void> get awake => _resting?.future ?? Future.value();

  void start() {
    WidgetsBinding.instance.addObserver(this);
    _player.addListener(_check);
    _check();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (visible == _visible) return;
    _visible = visible;
    _check();
    notifyListeners();
  }

  void _check() {
    if (_visible || _isPlaying()) {
      _timer?.cancel();
      _timer = null;
      final resting = _resting;
      if (resting == null) return;
      _resting = null;
      resting.complete();
      notifyListeners();
    } else if (_resting == null) {
      _timer ??= Timer(after, () {
        _timer = null;
        _resting = Completer();
        notifyListeners();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _player.removeListener(_check);
    _timer?.cancel();
    _resting?.complete();
    _resting = null;
    super.dispose();
  }
}

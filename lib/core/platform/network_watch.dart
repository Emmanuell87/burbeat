// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/logging.dart';

/// Whether the phone is on mobile data: no Wi‑Fi or Ethernet network up
/// (whatever a VPN on top says). Android tells each change; elsewhere it's
/// never on mobile data.
class NetworkWatch extends ChangeNotifier {
  NetworkWatch._(Stream<bool>? changes) {
    _sub = changes?.listen(
      _set,
      onError: (Object e) => logW('[Network] watch failed: $e'),
    );
  }

  /// The phone's network, from Android.
  factory NetworkWatch.android() =>
      NetworkWatch._(_channel.receiveBroadcastStream().map((e) => e == true));

  /// Never on mobile data (desktop).
  NetworkWatch.none() : this._(null);

  /// On mobile data as [changes] say (tests).
  @visibleForTesting
  NetworkWatch.from(Stream<bool> changes) : this._(changes);

  static const _channel = EventChannel('burbeat/network');

  StreamSubscription<bool>? _sub;
  bool _onMobileData = false;

  bool get onMobileData => _onMobileData;

  void _set(bool mobile) {
    if (mobile == _onMobileData) return;
    _onMobileData = mobile;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

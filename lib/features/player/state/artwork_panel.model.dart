// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/foundation.dart';

class ArtworkPanelModel extends ChangeNotifier {
  bool _showLyrics = false;
  bool get showLyrics => _showLyrics;

  /// True when the player was opened specifically by tapping the lyrics button.
  bool _openedByLyrics = false;
  bool get openedByLyrics => _openedByLyrics;

  void setOpenedByLyrics(bool value) {
    _openedByLyrics = value;
  }

  void toggleLyrics() {
    _showLyrics = !_showLyrics;
    notifyListeners();
  }

  void setLyrics(bool value) {
    if (_showLyrics == value) return;
    _showLyrics = value;
    notifyListeners();
  }
}

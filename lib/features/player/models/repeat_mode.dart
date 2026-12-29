// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import '../../../core/l10n/language.dart';

/// Playback repeat behavior for the queue.
enum RepeatMode { off, one, all }

/// Convenience helpers for business logic & UI labels.
extension RepeatModeX on RepeatMode {
  bool get isOff => this == RepeatMode.off;

  bool get isOne => this == RepeatMode.one;

  bool get isAll => this == RepeatMode.all;

  /// Cycle order: off → one → all → off
  RepeatMode next() {
    switch (this) {
      case RepeatMode.off:
        return RepeatMode.all;
      case RepeatMode.all:
        return RepeatMode.one;
      case RepeatMode.one:
        return RepeatMode.off;
    }
  }

  /// Short, human-readable label.
  String get label {
    switch (this) {
      case RepeatMode.off:
        return tr.repeatOff;
      case RepeatMode.one:
        return tr.repeatOne;
      case RepeatMode.all:
        return tr.repeatAll;
    }
  }
}

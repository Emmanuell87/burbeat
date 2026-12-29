// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/foundation.dart';

/// Which layout the app shows: the phone one (bottom tabs, mini player) or
/// the desktop one (sidebar, panels, player bar).
///
/// It follows the platform. Debug builds on desktop can switch to the phone
/// layout to preview it ([togglePreview], F10); release builds can't, so
/// there the other layout is left out of the build.
abstract final class FormFactor {
  // A getter, not a field: the compiler folds it to a constant per platform.
  static bool get _platformIsMobile => Platform.isAndroid || Platform.isIOS;

  static final ValueNotifier<bool> _preview = ValueNotifier(false);

  /// Whether the phone layout is on screen.
  static bool get isMobile =>
      _platformIsMobile || (kDebugMode && _preview.value);

  /// Whether the phone layout is being previewed on desktop (debug only).
  static bool get isPreview => kDebugMode && _preview.value;

  /// Notifies when [isMobile] changes (only the debug preview changes it).
  static ValueListenable<bool> get changes => _preview;

  /// Debug builds on desktop: switches between the desktop layout and a
  /// preview of the phone one.
  static void togglePreview() {
    if (!kDebugMode || _platformIsMobile) return;
    _preview.value = !_preview.value;
  }
}

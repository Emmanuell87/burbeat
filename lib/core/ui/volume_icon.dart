// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The speaker for a volume (0.0–1.0): crossed out, or with more waves the
/// louder.
IconData volumeIcon(double volume) {
  if (volume <= 0.0001) return LucideIcons.volumeX;
  if (volume < 0.20) return LucideIcons.volume;
  if (volume < 0.60) return LucideIcons.volume1;
  return LucideIcons.volume2;
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

/// Formats a [Duration] as `m:ss` or `h:mm:ss` (no leading zero for hours).
String formatTimestamp(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).abs();
  final s = d.inSeconds.remainder(60).abs();
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '$m:${s.toString().padLeft(2, '0')}';
}

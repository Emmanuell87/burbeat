// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';

import '../theme/custom_colors.dart';

/// Spacing of a section's content (Library, Playlists, Search, Home).
abstract final class ContentLayout {
  /// Side inset. Headers get it from InsetColumn; lists put it in their own
  /// padding ([listPadding]), so they (and their scrollbar) reach the
  /// panel's edge.
  static const double inset = 16;

  /// A section list's padding. The bottom 16 is breathing room after the
  /// last item, so it doesn't sit flush against the panel's end.
  static const listPadding = EdgeInsets.fromLTRB(inset, 0, inset, 16);
}

/// Faint line between a toolbar and the list it controls.
class ToolbarDivider extends StatelessWidget {
  const ToolbarDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Divider(
        height: 1,
        thickness: 1,
        color: colors.textPrimary.withValues(alpha: 0.06),
      ),
    );
  }
}

/// A song's length as a clock: "3:07", "1:02:05".
String clockLabel(int seconds) {
  final h = seconds ~/ 3600;
  final m = seconds ~/ 60 % 60;
  final s = (seconds % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

/// "48 min" or "1 h 12 min" for [seconds].
String lengthLabel(int seconds) {
  final minutes = (seconds / 60).round();
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

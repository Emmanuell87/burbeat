// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/ui/menu_tile.dart';
import '../state/queue_state.model.dart';

/// The queue entries of a song's menu: "Play next" and "Add to queue".
/// Handle the chosen value with [handleQueueMenu].
List<PopupMenuItem<String>> queueMenuItems(CustomColors colors) {
  PopupMenuItem<String> item(String value, IconData icon, String label) =>
      MenuTile(
        value: value,
        child: Row(
          children: [
            Icon(icon, color: colors.textPrimary, size: AppIconSize.action),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(color: colors.textPrimary)),
          ],
        ),
      );
  return [
    item('next', LucideIcons.listStart, tr.playNext),
    item('queue', LucideIcons.listEnd, tr.addToQueue),
  ];
}

/// Handles the queue entries of a song menu (see [queueMenuItems]).
/// Returns false for other values.
bool handleQueueMenu(BuildContext context, String value, Song song) {
  final queue = context.read<QueueStateModel>();
  final String message;
  switch (value) {
    case 'next':
      queue.playNext(song);
      message = tr.willPlayNext(song.title);
    case 'queue':
      queue.addToQueue(song);
      message = tr.addedToQueue(song.title);
    default:
      return false;
  }
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  return true;
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../queue/state/queue_state.model.dart';
import '../../sync/state/library_sync.dart';

/// A song row (home, library, a playlist): artwork, title and artist, with
/// an optional [trailing] (usually its ⋮ menu) and [onLongPress] (the
/// phone opens the same menu).
///
/// The row of the song in the player is highlighted; when that changes,
/// only the rows involved rebuild.
class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.song,
    required this.onTap,
    this.onLongPress,
    this.artSize = 52,
    this.trailing,
    this.number,
  });

  final Song song;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Side of the square artwork.
  final double artSize;
  final Widget? trailing;

  /// Its place in a numbered list (a playlist on desktop), before the art.
  final int? number;

  /// Width of [number]'s column; a list's column header lines up with it.
  static const double numberWidth = 28;

  /// Background of the current song's row: the brand purple, faint.
  static Color playingColor(CustomColors colors) =>
      colors.brand.withValues(alpha: 0.14);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final where = SongPlace.of(song, context.watch<LibrarySync?>());
    return Selector<QueueStateModel, bool>(
      selector: (_, q) =>
          song.id != null && q.current?.youtubeId == song.youtubeId,
      builder: (context, playing, _) => ListTile(
        onTap: onTap,
        onLongPress: onLongPress,
        selected: playing,
        selectedTileColor: playingColor(colors),
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (number case final n?) ...[
              SizedBox(
                width: numberWidth,
                child: Text(
                  '$n',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: playing
                        ? Theme.of(context).colorScheme.primary
                        : colors.textSecondary,
                    fontSize: AppTextSize.body,
                  ),
                ),
              ),
              const SizedBox(width: 16),
            ],
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: song.thumbnailUrl != null
                  ? Image.file(
                      File(song.thumbnailUrl!),
                      width: artSize,
                      height: artSize,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SongArtPlaceholder(),
                    )
                  : const SongArtPlaceholder(),
            ),
          ],
        ),
        title: Text(
          song.title,
          overflow: TextOverflow.ellipsis,
          style: playing
              ? TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                )
              : TextStyle(
                  color: where == SongPlace.away
                      ? colors.textSecondary.withValues(alpha: 0.6)
                      : colors.textPrimary,
                ),
        ),
        subtitle: Row(
          children: [
            if (where.icon case final icon?) ...[
              Icon(
                icon,
                size: 14,
                color: switch (where) {
                  SongPlace.here => colors.success,
                  SongPlace.away => colors.textSecondary.withValues(alpha: 0.6),
                  _ => colors.textSecondary,
                },
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                where == SongPlace.away ? tr.onlyOnThePc : song.author,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: where == SongPlace.away
                      ? colors.textSecondary.withValues(alpha: 0.6)
                      : colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        trailing: trailing,
      ),
    );
  }
}

/// Where a song of the library plays from, shown by its row. For songs
/// with their file here, only on a device paired with the PC.
enum SongPlace {
  /// Not shared, or nothing to tell.
  none(null),

  /// Downloaded on this device.
  here(LucideIcons.circleCheck),

  /// A copy kept from hearing it from the PC (a PC with an arrow down:
  /// copied from it).
  recent(LucideIcons.monitorDown),

  /// Plays from the PC.
  pc(LucideIcons.monitor),

  /// Only on the PC, which can't be reached now.
  away(LucideIcons.monitorOff),

  /// Downloaded nowhere: it's heard by streaming from YouTube.
  stream(LucideIcons.cloud);

  const SongPlace(this.icon);

  final IconData? icon;

  static SongPlace of(Song song, LibrarySync? sync) {
    if (song.id == null) return none;
    if (sync == null || sync.role != SyncRole.paired) {
      return song.isStream ? stream : none;
    }
    if (!song.isStream) return here;
    if (sync.hasRecent(song.youtubeId)) return recent;
    if (!sync.isOnPc(song.youtubeId)) return stream;
    if (!sync.pcAway) return pc;
    return sync.outOfReach(song) ? away : stream;
  }
}

/// Artwork stand-in for a song without an image: a music note on a faint
/// square.
class SongArtPlaceholder extends StatelessWidget {
  const SongArtPlaceholder({super.key, this.size = 60});

  /// Side of the square.
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.textSecondary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Icon(
        LucideIcons.eighthNotes,
        color: colors.textSecondary,
        size: AppIconSize.artRow,
      ),
    );
  }
}

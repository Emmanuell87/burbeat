// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../downloads/state/collection_downloads.dart';
import '../../downloads/state/song_downloads.dart';
import '../../library/state/library_model.dart';
import '../../playlists/state/playlists_model.dart';
import '../../streaming/stream_actions.dart';
import '../models/search_result.dart';
import 'search_result_art.dart';

/// Over a pasted album's or playlist's songs: its cover, what it is, its
/// name, who made it and how many songs; Play (from its first song) and
/// Download all (into a playlist of the same name), which says "In your
/// library" once every song is.
class CollectionHeader extends StatelessWidget {
  const CollectionHeader({
    super.key,
    required this.collection,
    required this.screenContext,
    this.coverSize = 160,
    this.stacked = false,
  });

  final LinkCollection collection;

  /// The screen's (it outlives the header): playing and the messages.
  final BuildContext screenContext;
  final double coverSize;

  /// The cover above the rest, centered (the phone), not beside it.
  final bool stacked;

  Future<void> _downloadAll(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(screenContext);
    final message = await CollectionDownloads(
      downloads: context.read<SongDownloads>(),
      library: context.read<LibraryModel>(),
      playlists: context.read<PlaylistsModel>(),
    ).downloadAll(collection);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final library = context.watch<LibraryModel>();
    final missing = collection.songs
        .where((s) => !library.has(s.youtubeId))
        .length;
    final count = collection.songs.length;
    final meta = [
      if (collection.author.isNotEmpty) collection.author,
      ?collection.year,
      tr.songs(count),
    ].join(' · ');
    final buttons = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: () => playCollection(screenContext, collection),
          icon: const Icon(LucideIcons.play, size: AppIconSize.small),
          label: Text(tr.play),
        ),
        OutlinedButton.icon(
          onPressed: missing == 0 ? null : () => _downloadAll(context),
          icon: Icon(
            missing == 0 ? LucideIcons.check : LucideIcons.download,
            size: AppIconSize.small,
          ),
          label: Text(
            missing == 0
                ? tr.inYourLibrary
                : missing == count
                ? tr.downloadAll
                : tr.downloadMore(missing),
          ),
        ),
      ],
    );
    final cover = ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SearchResultArt(url: collection.thumbnailUrl, size: coverSize),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          collection.kindShown,

          style: TextStyle(
            color: colors.textSecondary,
            fontSize: AppTextSize.meta,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          collection.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: AppTextSize.pageTitle,
            fontWeight: FontWeight.w700,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          meta,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: AppTextSize.meta,
          ),
        ),
        const SizedBox(height: 12),
        buttons,
      ],
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: cover),
          const SizedBox(height: 16),
          words,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        cover,
        const SizedBox(width: 16),
        Expanded(child: words),
      ],
    );
  }
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/language.dart';
import '../../core/theme/custom_colors.dart';
import '../../core/theme/text_styles.dart';
import '../../core/ui/content_layout.dart';
import '../library/state/library_model.dart';
import '../library/widgets/song_tile.dart';
import '../metrics/widgets/played_shelf.dart';
import '../queue/state/queue_state.model.dart';

/// Home: the songs played last and most (rows of covers, once there are),
/// then the 30 most recently added songs.
class HomeView extends StatelessWidget {
  const HomeView({super.key, required this.scrollKey});

  /// Keys the list, so each visit keeps its own scroll offset.
  final Key scrollKey;

  static const _songCount = 30;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final library = context.watch<LibraryModel>();
    final songs = library.songs;
    final count = songs.length > _songCount ? _songCount : songs.length;
    const inset = ContentLayout.inset;
    return CustomScrollView(
      key: scrollKey,
      slivers: [
        for (final list in PlayedList.values)
          SliverToBoxAdapter(
            child: PlayedShelf(
              list: list,
              padding: const EdgeInsets.fromLTRB(inset, 0, inset, 24),
              cardSize: 150,
              titleSize: AppTextSize.screenTitle,
              arrows: true,
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(inset, 0, inset, 12),
            child: Text(
              tr.recentlyAdded,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: AppTextSize.screenTitle,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        if (songs.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                tr.noSongsYetDesktop,
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
          )
        else
          SliverPadding(
            padding: ContentLayout.listPadding,
            sliver: SliverList.builder(
              itemCount: count,
              itemBuilder: (context, i) => SongTile(
                song: songs[i],
                onTap: () => context.read<QueueStateModel>().setBaseQueue(
                  songs,
                  startAt: i,
                ),
                artSize: 48,
              ),
            ),
          ),
      ],
    );
  }
}

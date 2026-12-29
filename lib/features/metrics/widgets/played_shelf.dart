// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/platform/form_factor.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../library/widgets/song_tile.dart';
import '../../queue/state/queue_state.model.dart';
import '../data/play_log.dart';
import '../state/listening_model.dart';

/// Which of the listening lists a shelf shows.
enum PlayedList {
  recent('Recently played'),
  top('Most played');

  const PlayedList(this.place);

  /// Its name as where a queue comes from (see placeShown).
  final String place;

  String get title => switch (this) {
    recent => tr.recentlyPlayed,
    top => tr.mostPlayed,
  };
}

/// A row of covers from the listening here (Home, Search): the songs
/// played last or most. A tap plays that song, then the rest of the row.
/// Nothing shows until there is something to show ("Most played" waits
/// for a song played more than once, or it would be the recent ones).
///
/// The phone swipes it; the PC (no swiping with a mouse) has arrows by its
/// title.
class PlayedShelf extends StatefulWidget {
  const PlayedShelf({
    super.key,
    required this.list,
    this.padding = EdgeInsets.zero,
    this.cardSize = 132,
    this.titleSize = AppTextSize.sectionHeading,
    this.arrows = false,
  });

  final PlayedList list;

  /// Around the title and the row (the row scrolls past it to the edges).
  final EdgeInsets padding;
  final double cardSize;
  final double titleSize;

  /// Arrows by the title that move the row (the PC).
  final bool arrows;

  /// Whether [list] has something to show.
  static bool shows(ListeningModel l, PlayedList list) => switch (list) {
    PlayedList.recent => l.recent.isNotEmpty,
    PlayedList.top => l.top.isNotEmpty && l.top.first.plays > 1,
  };

  @override
  State<PlayedShelf> createState() => _PlayedShelfState();
}

class _PlayedShelfState extends State<PlayedShelf> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _page(int direction) {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    final to = (pos.pixels + direction * pos.viewportDimension * 0.8).clamp(
      0.0,
      pos.maxScrollExtent,
    );
    _scroll.animateTo(
      to,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final listening = context.watch<ListeningModel>();
    if (!PlayedShelf.shows(listening, widget.list)) {
      return const SizedBox.shrink();
    }
    final played = widget.list == PlayedList.recent
        ? listening.recent
        : listening.top;
    final pad = widget.padding;
    final textHeight = MediaQuery.textScalerOf(context).scale(40);
    return Padding(
      padding: EdgeInsets.only(top: pad.top, bottom: pad.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.only(left: pad.left, right: pad.right),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.list.title,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: widget.titleSize,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (widget.arrows) ...[
                  _Arrow(
                    icon: LucideIcons.chevronLeft,
                    tooltip: tr.back,
                    onTap: () => _page(-1),
                  ),
                  _Arrow(
                    icon: LucideIcons.chevronRight,
                    tooltip: tr.scrollMore,
                    onTap: () => _page(1),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: widget.cardSize + 8 + textHeight,
            child: ListView.separated(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.only(left: pad.left, right: pad.right),
              itemCount: played.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => _Card(
                played: played[i],
                size: widget.cardSize,
                colors: colors,
                onTap: () => context.read<QueueStateModel>().setBaseQueue(
                  listening.songsFor(played),
                  startAt: i,
                  from: (kind: 'Home', name: widget.list.place),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
      icon: Icon(icon, size: AppIconSize.action, color: colors.textSecondary),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.played,
    required this.size,
    required this.colors,
    required this.onTap,
  });

  final PlayedSong played;
  final double size;
  final CustomColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final listening = context.read<ListeningModel>();
    // The library's cover first (it may have changed since).
    final song = listening.songFor(played);
    final cover = song.thumbnailUrl ?? ListeningModel.coverOf(played);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return SizedBox(
      width: size,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox.square(
                dimension: size,
                child: cover != null
                    ? Image.file(
                        File(cover),
                        fit: BoxFit.cover,
                        cacheWidth: (size * dpr).round(),
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) =>
                            SongArtPlaceholder(size: size),
                      )
                    : SongArtPlaceholder(size: size),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: FormFactor.isMobile
                    ? AppTextSize.body
                    : AppTextSize.compactTitle,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              song.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: FormFactor.isMobile
                    ? AppTextSize.meta
                    : AppTextSize.tiny,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

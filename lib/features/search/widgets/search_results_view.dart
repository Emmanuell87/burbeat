// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/ui/content_layout.dart';
import '../../downloads/widgets/keep_button.dart';
import '../../library/widgets/song_tile.dart';
import '../../queue/state/queue_state.model.dart';
import '../state/search_model.dart';
import '../../streaming/search_result_menu.dart';
import '../../streaming/stream_actions.dart';
import '../../streaming/stream_songs.dart';
import '../models/search_result.dart';
import 'collection_header.dart';
import 'search_result_art.dart';

/// The results of a search, on desktop. A title says it's a search and for
/// what (so it isn't taken for the library, whose rows look the same).
/// Then a band: the top result as a card, with the next [bandRows] beside
/// it; the rest below, across the whole width. All of it scrolls together.
///
/// Clicking a result plays it (by streaming, or its file if it's
/// downloaded); the one playing is tinted like in the library. Each has a
/// download button (off while a download runs) and a ⋮ menu.
class SearchResultsView extends StatelessWidget {
  const SearchResultsView({
    super.key,
    required this.query,
    required this.results,
    required this.onDownload,
    required this.scrollKey,
    this.collection,
  });

  /// What was searched for.
  final String query;

  final List<SearchResult> results;

  /// A pasted album or playlist ([results] are its songs): its header, then
  /// its songs in order, each playing the rest after it.
  final LinkCollection? collection;

  /// Downloads a result into the library.
  final void Function(SearchResult result) onDownload;

  /// Keys the list, so each visit keeps its own scroll offset.
  final Key scrollKey;

  /// Results beside the top one.
  static const bandRows = 4;

  /// Below this width the top result goes above the rows, not beside them.
  static const sideBySideWidth = 560.0;

  /// Width of the top result's card beside the rows.
  static const topCardWidth = 240.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    // Outlives the rows: the menus' dialogs and downloads use it.
    final screen = context;
    final beside = results.skip(1).take(bandRows).toList();
    final rest = results.skip(1 + bandRows).toList();
    const inset = EdgeInsets.symmetric(horizontal: ContentLayout.inset);
    if (collection case final c?) {
      return CustomScrollView(
        key: scrollKey,
        slivers: [
          SliverPadding(
            padding: inset.copyWith(top: 8, bottom: 20),
            sliver: SliverToBoxAdapter(
              child: CollectionHeader(collection: c, screenContext: screen),
            ),
          ),
          SliverPadding(
            padding: ContentLayout.listPadding,
            sliver: SliverList.builder(
              itemCount: c.songs.length,
              itemBuilder: (_, i) => _resultTile(
                screen,
                c.songs[i],
                colors,
                onTap: () => playCollection(screen, c, start: i),
              ),
            ),
          ),
        ],
      );
    }
    return CustomScrollView(
      key: scrollKey,
      slivers: [
        SliverPadding(
          padding: inset,
          sliver: SliverToBoxAdapter(
            child: _Header(query: query, count: results.length),
          ),
        ),
        if (results.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                tr.noResults,
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
          )
        else ...[
          SliverPadding(
            padding: inset,
            sliver: SliverToBoxAdapter(
              child: LayoutBuilder(
                builder: (context, box) => _band(
                  screen,
                  results.first,
                  beside,
                  colors,
                  sideBySide: box.maxWidth >= sideBySideWidth,
                ),
              ),
            ),
          ),
          if (rest.isNotEmpty) ...[
            SliverPadding(
              padding: inset.copyWith(top: 16),
              sliver: SliverToBoxAdapter(
                child: _Label(tr.moreResults, colors: colors),
              ),
            ),
            SliverPadding(
              padding: ContentLayout.listPadding,
              sliver: SliverList.builder(
                itemCount: rest.length,
                itemBuilder: (_, i) => _resultTile(screen, rest[i], colors),
              ),
            ),
          ] else
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ],
    );
  }

  /// The top result and the rows beside it (or under it, if narrow).
  Widget _band(
    BuildContext context,
    SearchResult top,
    List<SearchResult> beside,
    CustomColors colors, {
    required bool sideBySide,
  }) {
    final rows = [for (final r in beside) _resultTile(context, r, colors)];
    // Alone (nothing beside it) it's a wide card too.
    final stacked = !sideBySide || rows.isEmpty;
    final card = _TopResult(
      result: top,
      onDownload: () => onDownload(top),
      screenContext: context,
      compact: stacked,
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Label(tr.topResult, colors: colors),
          card,
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 12),
            _Label(tr.songsTab, colors: colors),
            ...rows,
          ],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: topCardWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Label(tr.topResult, colors: colors),
                Expanded(child: card),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Label(tr.songsTab, colors: colors),
                ...rows,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultTile(
    BuildContext context,
    SearchResult result,
    CustomColors colors, {
    VoidCallback? onTap,
  }) {
    return Selector<QueueStateModel, bool>(
      selector: (_, q) => q.current?.youtubeId == result.youtubeId,
      builder: (_, playing, _) =>
          _tile(context, result, colors, playing, onTap: onTap),
    );
  }

  /// [context]: the view's (it outlives the row).
  Widget _tile(
    BuildContext context,
    SearchResult result,
    CustomColors colors,
    bool playing, {
    VoidCallback? onTap,
  }) {
    final duration = result.durationFormatted;
    return ListTile(
      selected: playing,
      selectedTileColor: SongTile.playingColor(colors),
      onTap: onTap ?? () => playSearchResult(context, result),
      leading: SearchResultArt(url: result.thumbnailUrl, size: 52),
      title: Text(
        result.title,
        overflow: TextOverflow.ellipsis,
        style: playing
            ? TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w600,
              )
            : TextStyle(color: colors.textPrimary),
      ),
      subtitle: result.author.isEmpty
          ? null
          : Text(
              result.author,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.textSecondary),
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (duration.isNotEmpty)
            Text(
              duration,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: AppTextSize.meta,
                fontWeight: FontWeight.w400,
              ),
            ),
          KeepButton(
            videoId: result.youtubeId,
            onKeep: () => addToLibrary(context, songOfResult(result)),
            onDownload: () => onDownload(result),
          ),
          SearchResultMenuButton(result: result, screenContext: context),
        ],
      ),
    );
  }
}

/// "Search", what was searched for, and how many results came.
class _Header extends StatelessWidget {
  const _Header({required this.query, required this.count});

  final String query;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final meta = TextStyle(
      color: colors.textSecondary,
      fontSize: AppTextSize.meta,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              LucideIcons.search,
              size: AppIconSize.tiny,
              color: colors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(tr.search, style: meta),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          SearchModel.looksLikeLink(query) ? tr.fromTheLink : '“$query”',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: AppTextSize.pageTitle,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(tr.results(count), style: meta),
        const ToolbarDivider(),
      ],
    );
  }
}

/// A small heading over a part of the results ("Top result", "Songs").
class _Label extends StatelessWidget {
  const _Label(this.text, {required this.colors});

  final String text;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: TextStyle(
        color: colors.textSecondary,
        fontSize: AppTextSize.meta,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// The top result as a card: a large cover, its title and artist, a round
/// play button, its ♡ (or download) button and ⋮ menu. Clicking it plays it;
/// while it plays, it's tinted like a playing row. [compact]: cover and text side
/// by side (a narrow window).
class _TopResult extends StatelessWidget {
  const _TopResult({
    required this.result,
    required this.onDownload,
    required this.screenContext,
    required this.compact,
  });

  final SearchResult result;
  final VoidCallback onDownload;
  final BuildContext screenContext;
  final bool compact;

  static const double _cover = 96;
  static const double _play = 44;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final playing = context.select<QueueStateModel, bool>(
      (q) => q.current?.youtubeId == result.youtubeId,
    );
    final url = result.thumbnailUrl;
    final cover = SearchResultArt(
      url: url == null ? null : StreamSongs.largestCover(url),
      size: _cover,
    );
    final titles = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          result.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: playing
                ? Theme.of(context).colorScheme.primary
                : colors.textPrimary,
            fontSize: AppTextSize.screenTitle,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          [
            if (result.author.isNotEmpty) result.author,
            if (result.durationFormatted.isNotEmpty) result.durationFormatted,
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: AppTextSize.meta,
          ),
        ),
      ],
    );
    final actions = Row(
      children: [
        Material(
          color: colors.brand,
          shape: const CircleBorder(),
          child: Tooltip(
            message: tr.play,
            excludeFromSemantics: true, // the icon says it
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              customBorder: const CircleBorder(),
              onTap: () => playSearchResult(screenContext, result),
              child: SizedBox.square(
                dimension: _play,
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: AppIconSize.roundPlay,
                  color: Colors.white,
                  semanticLabel: tr.play,
                ),
              ),
            ),
          ),
        ),
        const Spacer(),
        KeepButton(
          videoId: result.youtubeId,
          onKeep: () => addToLibrary(screenContext, songOfResult(result)),
          onDownload: onDownload,
        ),
        SearchResultMenuButton(result: result, screenContext: screenContext),
      ],
    );
    return Material(
      color: playing
          ? SongTile.playingColor(colors)
          : colors.textPrimary.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () => playSearchResult(screenContext, result),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: compact
              ? Row(
                  children: [
                    cover,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [titles, const SizedBox(height: 8), actions],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    cover,
                    const SizedBox(height: 10),
                    titles,
                    const Spacer(),
                    const SizedBox(height: 8),
                    actions,
                  ],
                ),
        ),
      ),
    );
  }
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../app/navigation/app_navigator.dart';
import '../../../app/navigation/current_place.dart';
import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../features/downloads/data/download_service.dart';
import '../../../features/downloads/state/song_downloads.dart';
import '../../../features/downloads/widgets/download_actions.dart';
import '../../../features/downloads/widgets/keep_button.dart';
import '../../../features/downloads/widgets/downloads_panel.dart';
import '../../../features/search/models/search_result.dart';
import '../../../features/search/state/search_model.dart';
import '../../../features/library/widgets/song_tile.dart';
import '../../../features/queue/state/queue_state.model.dart';
import '../../../features/search/widgets/search_result_art.dart';
import '../../../features/streaming/search_result_menu.dart';
import '../../../features/streaming/stream_actions.dart';
import '../../../features/metrics/widgets/played_shelf.dart';
import '../../../features/search/widgets/collection_header.dart';

part 'mobile_search_typing.dart';

/// Search on the phone. Two pages, by the place on screen:
/// - the search page (no query yet): a search box and the recent searches
///   (in landscape without the title: the side panel says where you are);
/// - a search's results: back, the box with the query, the results with
///   each song's download state.
///
/// Typing is a place of its own ([_SearchInputPage], a [NavEntry.typing]
/// visit), drawn in the shell like the others: recent searches or
/// suggestions under the field, which stay while scrolling hides the
/// keyboard; then the tabs and the mini player show again (the keyboard
/// takes their room while it's up). Back leaves it. A pasted YouTube link
/// downloads that song instead of searching.
class MobileSearchView extends StatefulWidget {
  const MobileSearchView({super.key, required this.scrollKey});

  /// Keys the results list, so each visit keeps its own scroll offset.
  final Key scrollKey;

  @override
  State<MobileSearchView> createState() => _MobileSearchViewState();
}

class _MobileSearchViewState extends State<MobileSearchView> {
  static const double _inset = 16;

  late final CurrentPlace _place;
  late final AppNavigator _nav;
  late final SearchModel _search;

  @override
  void initState() {
    super.initState();
    _place = context.read<CurrentPlace>();
    _nav = context.read<AppNavigator>();
    // A search finishing fills in its visit's results: redraw.
    _search = context.read<SearchModel>()..addListener(_redraw);
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _search.removeListener(_redraw);
    super.dispose();
  }

  /// Opens the typing page with [text].
  void _type(String text) => _nav.go(NavEntry(AppRoute.search, typing: text));

  /// Searches [text] typed on the typing page, which goes away (back from
  /// the results returns to where typing started, not to typing).
  Future<void> _typed(String text) async {
    _nav.back();
    await _submit(text);
  }

  Future<void> _submit(String text) async {
    final raw = text.trim();
    if (raw.isEmpty) return;
    // A link shows its song, to play or download, like a search.
    try {
      await _search.search(raw);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is NotPairedException ? tr.notPaired : tr.searchFailed,
          ),
        ),
      );
    }
  }

  Future<void> _download(SearchResult result) => downloadWithMessage(
    context,
    SongDownloads.linkFor(result.youtubeId),
    song: result,
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final entry = _place.entry;
    if (entry.typing case final typing?) {
      return _SearchInputPage(
        // Each visit starts over with its own text.
        key: ValueKey(entry.id),
        initial: typing,
        onDone: _typed,
        onBack: _nav.back,
      );
    }
    final query = entry.searchQuery;
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    if (query == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!landscape)
            Padding(
              padding: const EdgeInsets.fromLTRB(_inset, 20, _inset, 0),
              child: Text(
                tr.search,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: AppTextSize.pageTitle,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(_inset, landscape ? 4 : 14, _inset, 0),
            child: _SearchBox(text: '', onTap: () => _type(''), colors: colors),
          ),
          const DownloadsRow(
            padding: EdgeInsets.fromLTRB(_inset, 10, _inset, 0),
          ),
          Expanded(
            child: _RecentSearches(
              search: _search,
              onPick: _submit,
              colors: colors,
              showPlayed: true,
            ),
          ),
        ],
      );
    }

    final results = _place.entry.searchResults;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(4, landscape ? 4 : 16, _inset, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: tr.back,
                onPressed: _nav.canGoBack ? _nav.back : null,
                icon: Icon(
                  LucideIcons.arrowLeft,
                  size: AppIconSize.touch,
                  color: colors.textPrimary,
                ),
              ),
              Expanded(
                child: _SearchBox(
                  text: query,
                  onTap: () => _type(query),
                  // × starts a new search.
                  onClear: () => _type(''),
                  colors: colors,
                ),
              ),
            ],
          ),
        ),
        const DownloadsRow(padding: EdgeInsets.fromLTRB(_inset, 10, _inset, 0)),
        Expanded(
          child: results == null
              ? const Center(child: CircularProgressIndicator())
              : _Results(
                  results: results,
                  collection: _place.entry.searchCollection,
                  scrollKey: widget.scrollKey,
                  onDownload: _download,
                  onPlay: (song) => playSearchResult(context, song),
                  screenContext: context,
                  colors: colors,
                ),
        ),
      ],
    );
  }
}

const _fieldFill = Color(0xFF1E1A22);
const _hint = Color(0xFFA8A3AD);
String get _hintText => tr.searchHintPhone;

/// Looks like the search field; tapping it opens the typing page.
class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.text,
    required this.onTap,
    required this.colors,
    this.onClear,
  });

  final String text;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _fieldFill,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Row(
            children: [
              const SizedBox(width: 14),
              const Icon(
                LucideIcons.search,
                size: AppIconSize.action,
                color: _hint,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text.isEmpty ? _hintText : text,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: text.isEmpty ? _hint : colors.textPrimary,
                    fontSize: AppTextSize.rowTitle,
                  ),
                ),
              ),
              if (onClear != null && text.isNotEmpty)
                IconButton(
                  tooltip: tr.clear,
                  onPressed: onClear,
                  icon: const Icon(
                    LucideIcons.x,
                    size: AppIconSize.action,
                    color: _hint,
                  ),
                )
              else
                const SizedBox(width: 14),
            ],
          ),
        ),
      ),
    );
  }
}

/// A song in the search lists: artwork, title, "artist · length" (or
/// plays), its ♡ (or download) button and its ⋮ menu. Tapping the row plays it
/// (by streaming, or its file if it's downloaded); the one playing is
/// tinted like in the library.
class _SongRow extends StatelessWidget {
  const _SongRow({
    required this.song,
    required this.onDownload,
    required this.onPlay,
    required this.screenContext,
    required this.colors,
  });

  final SearchResult song;
  final ValueChanged<SearchResult> onDownload;
  final ValueChanged<SearchResult> onPlay;
  final BuildContext screenContext;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      song.author,
      song.plays ?? song.durationFormatted,
    ].where((s) => s.isNotEmpty).join(' · ');
    final playing = context.select<QueueStateModel, bool>(
      (q) => q.current?.youtubeId == song.youtubeId,
    );
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      shape: const RoundedRectangleBorder(),
      selected: playing,
      selectedTileColor: SongTile.playingColor(colors),
      onTap: () => onPlay(song),
      leading: SearchResultArt(url: song.thumbnailUrl, size: 48),
      title: Text(
        song.title,
        overflow: TextOverflow.ellipsis,
        style: playing
            ? TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w600,
              )
            : TextStyle(color: colors.textPrimary),
      ),
      subtitle: subtitle.isEmpty
          ? null
          : Text(
              subtitle,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.textSecondary),
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KeepButton(
            videoId: song.youtubeId,
            onKeep: () => addToLibrary(screenContext, songOfResult(song)),
            onDownload: () => onDownload(song),
          ),
          SearchResultMenuButton(result: song, screenContext: screenContext),
        ],
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({
    required this.results,
    required this.scrollKey,
    required this.onDownload,
    required this.onPlay,
    required this.screenContext,
    required this.colors,
    this.collection,
  });

  final List<SearchResult> results;

  /// A pasted album or playlist ([results] are its songs): its header
  /// first, and a song plays the rest of it after.
  final LinkCollection? collection;
  final Key scrollKey;
  final ValueChanged<SearchResult> onDownload;
  final ValueChanged<SearchResult> onPlay;
  final BuildContext screenContext;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return Center(
        child: Text(
          tr.noResults,
          style: TextStyle(color: colors.textSecondary),
        ),
      );
    }
    return ListView.builder(
      key: scrollKey,
      padding: EdgeInsets.only(
        bottom: 16 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: results.length + 1,
      itemBuilder: (context, i) {
        final c = collection;
        if (i == 0 && c != null) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: CollectionHeader(
              collection: c,
              screenContext: screenContext,
              coverSize: 200,
              stacked: true,
            ),
          );
        }
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              tr.results(results.length),
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: AppTextSize.meta,
              ),
            ),
          );
        }
        return _SongRow(
          song: results[i - 1],
          onDownload: onDownload,
          onPlay: c == null
              ? onPlay
              : (_) => playCollection(screenContext, c, start: i - 1),
          screenContext: screenContext,
          colors: colors,
        );
      },
    );
  }
}

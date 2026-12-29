// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:burbeat/features/search/data/search_history.dart';
import 'package:burbeat/features/search/data/search_suggestions.dart';
import 'package:burbeat/core/theme/custom_colors.dart';
import 'package:burbeat/core/theme/text_styles.dart';
import 'package:burbeat/core/theme/icon_sizes.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';

import '../../library/state/library_model.dart';
import '../../library/widgets/song_tile.dart';

/// Dropdown under the search field: the library's songs that match the typed
/// text (picking one plays it), the recent searches that do (clock icon,
/// removable) and YouTube Music's suggestions (search icon). Listens to all of
/// them, so it updates as they change. Renders nothing when there are none. The row in [highlighted] (picked with the
/// arrow keys) is shaded and kept in view.
class SearchDropdown extends StatelessWidget {
  const SearchDropdown({
    super.key,
    required this.library,
    required this.history,
    required this.suggestions,
    required this.query,
    required this.width,
    required this.colors,
    required this.onSelected,
    required this.onPlay,
    required this.onSeeAll,
    this.highlighted,
  });

  /// The library's songs shown at most; with more, [seeAll] follows them.
  static const maxSongs = 4;

  /// The row that leads to all the songs that match, in [entries].
  static const seeAll = #seeAll;

  /// The rows, in order: the library's songs ([matches] in all) and the
  /// recent searches matching [text], then the suggestions not already among
  /// the searches.
  static ({
    List<Song> songs,
    int matches,
    List<String> recent,
    List<String> suggested,
  })
  rows(
    LibraryModel library,
    SearchHistory history,
    SearchSuggestions suggestions,
    String text,
  ) {
    final recent = history.matching(text);
    final seen = {for (final r in recent) r.toLowerCase()};
    final matching = library.matching(text);
    return (
      songs: matching.take(maxSongs).toList(),
      matches: matching.length,
      recent: recent,
      suggested: [
        for (final s in suggestions.items)
          if (seen.add(s.toLowerCase())) s,
      ],
    );
  }

  /// All rows in order, as the arrow keys go through them: a [Song] to play,
  /// [seeAll] or a text to search.
  static List<Object> entries(
    LibraryModel library,
    SearchHistory history,
    SearchSuggestions suggestions,
    String text,
  ) {
    final r = rows(library, history, suggestions, text);
    return [
      ...r.songs,
      if (r.matches > r.songs.length) seeAll,
      ...r.recent,
      ...r.suggested,
    ];
  }

  final LibraryModel library;
  final SearchHistory history;
  final SearchSuggestions suggestions;

  /// Current text of the field; recent searches are filtered by it.
  final ValueNotifier<TextEditingValue> query;
  final double width;
  final CustomColors colors;
  final ValueChanged<String> onSelected;
  final ValueChanged<Song> onPlay;

  /// Shows in the library all its songs that match.
  final VoidCallback onSeeAll;

  /// The row picked with the keyboard, if any (see [entries]).
  final ValueListenable<Object?>? highlighted;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          library,
          history,
          suggestions,
          query,
          ?highlighted,
        ]),
        builder: (context, _) {
          final (:songs, :matches, :recent, :suggested) = rows(
            library,
            history,
            suggestions,
            query.value.text,
          );
          final lit = highlighted?.value;
          if (songs.isEmpty && recent.isEmpty && suggested.isEmpty) {
            return const SizedBox.shrink();
          }

          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Material(
              elevation: 8,
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width, maxHeight: 460),
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  shrinkWrap: true,
                  children: [
                    if (songs.isNotEmpty) ...[
                      _Heading(tr.inLibrary, colors: colors),
                      for (final s in songs)
                        _Row.song(
                          s,
                          colors: colors,
                          lit: s == lit,
                          onTap: () => onPlay(s),
                        ),
                      if (matches > songs.length)
                        _Row(
                          text: tr.seeAllInLibrary(matches),
                          icon: LucideIcons.listFilter,
                          colors: colors,
                          lit: lit == seeAll,
                          onTap: onSeeAll,
                        ),
                      if (recent.isNotEmpty || suggested.isNotEmpty)
                        const Divider(height: 12),
                    ],
                    if (recent.isNotEmpty) ...[
                      _RecentHeader(colors: colors, onClear: history.clear),
                      for (final q in recent)
                        _Row(
                          text: q,
                          icon: LucideIcons.clock,
                          colors: colors,
                          lit: q == lit,
                          onTap: () => onSelected(q),
                          onRemove: () => history.remove(q),
                        ),
                    ],
                    if (recent.isNotEmpty && suggested.isNotEmpty)
                      const Divider(height: 12),
                    if (suggested.isNotEmpty)
                      _Heading(tr.online, colors: colors),
                    for (final s in suggested)
                      _Row(
                        text: s,
                        icon: LucideIcons.search,
                        colors: colors,
                        lit: s == lit,
                        onTap: () => onSelected(s),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// What the rows under it are.
class _Heading extends StatelessWidget {
  const _Heading(this.text, {required this.colors});

  final String text;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: colors.textSecondary,
        fontSize: AppTextSize.meta,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _RecentHeader extends StatelessWidget {
  const _RecentHeader({required this.colors, required this.onClear});

  final CustomColors colors;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              tr.recentSearches,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: AppTextSize.meta,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: onClear,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(fontSize: AppTextSize.meta),
            ),
            child: Text(tr.clearHistory),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatefulWidget {
  const _Row({
    required this.text,
    required this.icon,
    required this.colors,
    required this.onTap,
    this.lit = false,
    this.onRemove,
  }) : song = null;

  /// A song of the library: its cover, title and artist.
  _Row.song(
    Song this.song, {
    required this.colors,
    required this.onTap,
    this.lit = false,
  }) : text = song.title,
       icon = null,
       onRemove = null;

  final Song? song;
  final String text;
  final IconData? icon;
  final CustomColors colors;
  final VoidCallback onTap;

  /// Picked with the arrow keys.
  final bool lit;

  /// Only recent searches can be removed.
  final VoidCallback? onRemove;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  @override
  void didUpdateWidget(covariant _Row old) {
    super.didUpdateWidget(old);
    if (widget.lit && !old.lit) {
      // Bring it into view when the arrows reach it past the edge.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        for (final policy in const [
          ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        ]) {
          Scrollable.ensureVisible(context, alignmentPolicy: policy);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final _Row(:song, :text, :icon, :colors, :onTap, :onRemove) = widget;
    final title = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: colors.textPrimary, fontSize: AppTextSize.body),
    );
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Container(
        color: widget.lit ? colors.textSecondary.withValues(alpha: 0.12) : null,
        height: song == null ? 40 : 52,
        child: Padding(
          padding: const EdgeInsets.only(left: 16, right: 4),
          child: Row(
            children: [
              if (song == null)
                Icon(icon, size: AppIconSize.small, color: colors.textSecondary)
              else
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox.square(
                    dimension: 38,
                    child: song.thumbnailUrl == null
                        ? const SongArtPlaceholder()
                        : Image.file(
                            File(song.thumbnailUrl!),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const SongArtPlaceholder(),
                          ),
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: song == null
                    ? title
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          title,
                          Text(
                            song.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: AppTextSize.meta,
                            ),
                          ),
                        ],
                      ),
              ),
              if (song != null)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    size: AppIconSize.action,
                    color: colors.textSecondary,
                  ),
                ),
              if (onRemove != null)
                IconButton(
                  tooltip: tr.removeFromHistory,
                  icon: Icon(
                    LucideIcons.x,
                    size: AppIconSize.small,
                    color: colors.textSecondary,
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: onRemove,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of 'mobile_search_view.dart';

/// Typing a search: the field on top; under it the recent searches while
/// it's empty, otherwise YouTube Music's suggestions. Scrolling hides the
/// keyboard and keeps the list.
class _SearchInputPage extends StatefulWidget {
  const _SearchInputPage({
    super.key,
    required this.initial,
    required this.onDone,
    required this.onBack,
  });

  final String initial;

  /// Searches the text (or downloads the pasted link).
  final ValueChanged<String> onDone;

  /// Leaves without searching.
  final VoidCallback onBack;

  @override
  State<_SearchInputPage> createState() => _SearchInputPageState();
}

class _SearchInputPageState extends State<_SearchInputPage> {
  // The cursor starts after the text it opens with, to go on from it or fix
  // it; × is there to start over.
  late final _controller = TextEditingController(text: widget.initial)
    ..selection = TextSelection.collapsed(offset: widget.initial.length);
  late final SearchModel _search;

  @override
  void initState() {
    super.initState();
    _search = context.read<SearchModel>()..textSet(widget.initial);
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    setState(() {}); // the × and the list below follow the text
    _search.textChanged(_controller.text);
  }

  void _done(String text) {
    if (text.trim().isEmpty) return;
    widget.onDone(text.trim());
  }

  /// Puts a suggestion in the field to keep typing from it.
  void _fill(String text) {
    final value = '$text ';
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final text = _controller.text.trim();
    final Widget below;
    if (text.isEmpty) {
      below = _RecentSearches(search: _search, onPick: _done, colors: colors);
    } else if (SearchModel.looksLikeLink(text)) {
      below = Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          tr.pressSearch,
          style: TextStyle(color: colors.textSecondary),
        ),
      );
    } else {
      below = _Suggestions(
        search: _search,
        onPick: _done,
        onFill: _fill,
        onDownload: (song) => downloadWithMessage(
          context,
          SongDownloads.linkFor(song.youtubeId),
          song: song,
        ),
        // The keyboard goes, so the mini player shows.
        onPlay: (song) {
          FocusScope.of(context).unfocus();
          playSearchResult(context, song);
        },
        screenContext: context,
        colors: colors,
      );
    }

    // In the shell: it paints the background and keeps clear of the
    // system bars.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 16, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: tr.back,
                onPressed: widget.onBack,
                icon: Icon(
                  LucideIcons.arrowLeft,
                  size: AppIconSize.touch,
                  color: colors.textPrimary,
                ),
              ),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: TextField(
                    controller: _controller,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _done,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: AppTextSize.rowTitle,
                    ),
                    cursorColor: colors.secondary,
                    decoration: InputDecoration(
                      hintText: _hintText,
                      hintStyle: TextStyle(
                        color: _hint,
                        fontSize: AppTextSize.rowTitle,
                      ),
                      filled: true,
                      fillColor: _fieldFill,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                      ),
                      suffixIcon: _controller.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: tr.clear,
                              onPressed: _controller.clear,
                              icon: const Icon(
                                LucideIcons.x,
                                size: AppIconSize.action,
                                color: _hint,
                              ),
                            ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: below),
      ],
    );
  }
}

class _RecentSearches extends StatelessWidget {
  const _RecentSearches({
    required this.search,
    required this.onPick,
    required this.colors,
    this.showPlayed = false,
  });

  /// The songs played last above (the search page; not while typing).
  final bool showPlayed;

  final SearchModel search;
  final ValueChanged<String> onPick;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: search.history,
      builder: (context, _) {
        final items = search.history.items;
        // The songs played last, over the searches (as YouTube Music).
        const played = PlayedShelf(
          list: PlayedList.recent,
          padding: EdgeInsets.fromLTRB(16, 18, 16, 0),
          titleSize: AppTextSize.screenTitle,
          cardSize: 112,
        );
        final hint = Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            tr.searchIntro,
            style: TextStyle(color: colors.textSecondary),
          ),
        );
        if (items.isEmpty && !showPlayed) return hint;
        return ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.only(
            bottom: 16 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (showPlayed) played,
            if (items.isEmpty)
              hint
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 4, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr.recentSearches,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: AppTextSize.screenTitle,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: search.history.clear,
                      style: TextButton.styleFrom(
                        foregroundColor: colors.textSecondary,
                      ),
                      child: Text(tr.clear),
                    ),
                  ],
                ),
              ),
            for (final q in items)
              ListTile(
                contentPadding: const EdgeInsets.only(left: 16, right: 4),
                shape: const RoundedRectangleBorder(),
                title: Text(q, overflow: TextOverflow.ellipsis),
                onTap: () => onPick(q),
                trailing: IconButton(
                  tooltip: tr.removeFromRecent,
                  onPressed: () => search.history.remove(q),
                  icon: Icon(
                    LucideIcons.x,
                    size: AppIconSize.action,
                    color: colors.textSecondary,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// What YouTube Music suggests for the text being typed, laid out like it
/// does: the first completions, then the songs it suggests, then the rest
/// of the completions.
class _Suggestions extends StatelessWidget {
  const _Suggestions({
    required this.search,
    required this.onPick,
    required this.onFill,
    required this.onDownload,
    required this.onPlay,
    required this.screenContext,
    required this.colors,
  });

  /// Completions shown before the songs.
  static const _textsFirst = 2;

  final SearchModel search;
  final ValueChanged<String> onPick;

  /// Puts a suggestion in the field without searching it.
  final ValueChanged<String> onFill;

  /// Downloads a suggested song.
  final ValueChanged<SearchResult> onDownload;

  /// Plays a suggested song.
  final ValueChanged<SearchResult> onPlay;

  /// The page's, for the songs' menus.
  final BuildContext screenContext;
  final CustomColors colors;

  Widget _text(String s) => ListTile(
    contentPadding: const EdgeInsets.only(left: 16, right: 4),
    shape: const RoundedRectangleBorder(),
    leading: Icon(
      LucideIcons.search,
      size: AppIconSize.action,
      color: colors.textSecondary,
    ),
    title: Text(s, overflow: TextOverflow.ellipsis),
    onTap: () => onPick(s),
    trailing: IconButton(
      tooltip: tr.editThisSearch,
      onPressed: () => onFill(s),
      icon: Icon(
        LucideIcons.arrowUpLeft,
        size: AppIconSize.action,
        color: colors.textSecondary,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: search.suggestions,
      builder: (context, _) {
        final texts = search.suggestions.items;
        final songs = search.suggestions.songs;
        final first = texts.take(_textsFirst);
        final rest = texts.skip(_textsFirst);
        return ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(top: 8, bottom: 16),
          children: [
            for (final t in first) _text(t),
            for (final song in songs)
              _SongRow(
                song: song,
                onDownload: onDownload,
                onPlay: onPlay,
                screenContext: screenContext,
                colors: colors,
              ),
            for (final t in rest) _text(t),
          ],
        );
      },
    );
  }
}

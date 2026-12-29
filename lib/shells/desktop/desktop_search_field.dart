// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../app/navigation/app_navigator.dart';
import '../../app/navigation/current_place.dart';
import '../../core/l10n/language.dart';
import '../../core/models/song.dart';
import '../../core/theme/custom_colors.dart';
import '../../core/theme/icon_sizes.dart';
import '../../core/theme/text_styles.dart';
import '../../features/downloads/data/download_service.dart';
import '../../features/downloads/data/util.dart';
import '../../features/downloads/state/song_downloads.dart';
import '../../features/downloads/widgets/download_actions.dart';
import '../../features/library/state/library_model.dart';
import '../../features/queue/state/queue_state.model.dart';
import '../../features/search/state/search_model.dart';
import '../../features/search/widgets/search_dropdown.dart';
import '../../features/search/widgets/search_dropdown_anchor.dart';

/// The top bar's search field: search YouTube Music or paste a link to
/// download. While focused it shows the library's songs that match (to play
/// them, or see them all in the library), recent searches and suggestions. Its
/// end shows the download progress, a search in progress, or a button to
/// download the pasted link / clear the text.
///
/// The keyboard goes through the dropdown: ↓/↑ move along its rows (past
/// either end, back to the typed text), Enter plays or searches the row picked
/// (or searches the text), Esc closes the dropdown and, once closed, leaves the field.
///
/// It shows the search on screen (empty elsewhere), so going back to a
/// search brings its text back.
class DesktopSearchField extends StatefulWidget {
  const DesktopSearchField({
    super.key,
    required this.onFocusChange,
    required this.onSeeInLibrary,
  });

  /// Whether the field has the keyboard focus (the shell turns its
  /// shortcuts off while typing).
  final ValueChanged<bool> onFocusChange;

  /// Shows the library filtered by a text.
  final ValueChanged<String> onSeeInLibrary;

  @override
  State<DesktopSearchField> createState() => _DesktopSearchFieldState();
}

class _DesktopSearchFieldState extends State<DesktopSearchField> {
  final _controller = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);

  /// The dropdown row picked with the arrow keys (null: the typed text).
  final _highlighted = ValueNotifier<Object?>(null);

  /// Closed with Esc; typing opens it again.
  bool _dropdownClosed = false;
  late final SearchModel _search = context.read<SearchModel>();
  late final LibraryModel _library = context.read<LibraryModel>();
  late final AppNavigator _nav = context.read<AppNavigator>();
  late final CurrentPlace _place = context.read<CurrentPlace>();

  /// True during a navigation that must keep the text (a pasted link, about
  /// to be queued).
  bool _keepText = false;

  /// The pasted link's song while it's queued or downloading: the field
  /// shows its progress.
  String? _linkId;

  @override
  void initState() {
    super.initState();
    _place.addListener(_onPlaceChanged);
    _controller.addListener(_onTextChanged);
    _focus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _place.removeListener(_onPlaceChanged);
    _focus.dispose();
    _controller.dispose();
    _highlighted.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    setState(() {}); // the end button depends on the text
    if (_controller.text != _lastText) {
      _lastText = _controller.text;
      _highlighted.value = null; // new rows: start over from the text
      _dropdownClosed = false;
    }
    // Suggestions only when the text (not just the cursor) changed.
    _search.textChanged(_controller.text);
  }

  String _lastText = '';

  void _onFocusChanged() {
    if (!_focus.hasFocus) {
      _highlighted.value = null;
      _dropdownClosed = false;
    }
    widget.onFocusChange(_focus.hasFocus);
  }

  /// The rows the dropdown shows now (none while closed or for a link).
  List<Object> get _rows {
    if (_dropdownClosed || SearchModel.looksLikeLink(_controller.text)) {
      return const [];
    }
    return SearchDropdown.entries(
      _library,
      _search.history,
      _search.suggestions,
      _controller.text,
    );
  }

  /// ↓/↑ through the dropdown, Esc to close it. Enter goes on to the
  /// field (onSubmitted), which searches the row picked.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      if (_rows.isNotEmpty) {
        setState(() => _dropdownClosed = true);
        _highlighted.value = null;
      } else {
        _focus.unfocus();
      }
      return KeyEventResult.handled;
    }
    final down = key == LogicalKeyboardKey.arrowDown;
    if (!down && key != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }
    final rows = _rows;
    if (rows.isEmpty) return KeyEventResult.ignored;
    // Positions: -1 is the typed text, then each row.
    final lit = _highlighted.value;
    final at = lit == null ? -1 : rows.indexOf(lit);
    var next = at + (down ? 1 : -1);
    if (next < -1) next = rows.length - 1;
    if (next >= rows.length) next = -1;
    _highlighted.value = next < 0 ? null : rows[next];
    return KeyEventResult.handled;
  }

  /// A new place is on screen: show its search (empty elsewhere).
  void _onPlaceChanged() {
    if (_keepText) return;
    final text = _place.entry.searchQuery ?? '';
    if (_controller.text == text) return;
    _search.textSet(text); // nobody typed: no suggestions
    _controller.text = text;
  }

  /// Enter, or picking a recent search or suggestion.
  Future<void> _submit() async {
    final picked = _highlighted.value;
    if (picked != null && _rows.contains(picked)) {
      if (picked is Song) return _play(picked);
      if (picked == SearchDropdown.seeAll) return _seeAll();
      _controller.text = picked as String;
    }
    _highlighted.value = null;
    final raw = _controller.text.trim();
    if (raw.isEmpty) return;
    // Close the recent-searches dropdown so it doesn't cover the results.
    _focus.unfocus();
    // A link shows its song, to play or download (the field's download
    // button downloads it at once); text searches go to the recent ones.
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

  /// Plays a song of the library, as from its list: the rest of it follows.
  void _play(Song song) {
    final songs = _library.orderedSongs;
    final at = songs.indexWhere((s) => s.youtubeId == song.youtubeId);
    if (at < 0) return;
    context.read<QueueStateModel>().setBaseQueue(songs, startAt: at);
    _focus.unfocus();
    _onPlaceChanged(); // nothing was searched: the text of the place
  }

  /// Shows in the library all its songs that match the text.
  void _seeAll() {
    final text = _controller.text.trim();
    _focus.unfocus();
    widget.onSeeInLibrary(text);
    _onPlaceChanged(); // also when the library was on screen already
  }

  /// Queues the pasted link and clears the field.
  Future<void> _downloadLink() async {
    final link = _controller.text.trim();
    if (link.isEmpty) return;
    final id = youtubeVideoId(link);
    setState(() => _linkId = id);
    _controller.clear();
    await downloadWithMessage(context, link);
    if (mounted && _linkId == id) setState(() => _linkId = null);
  }

  /// Clearing a search on screen returns to where the user was before
  /// searching.
  void _clear() {
    _controller.clear();
    if (_place.route == AppRoute.search) _nav.leaveSearch();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final search = context.watch<SearchModel>();
    final linkId = _linkId;
    final linkProgress = context.select<SongDownloads, double?>(
      (d) => linkId == null || d.statusOf(linkId) == null
          ? null
          : d.progressOf(linkId),
    );

    return Builder(
      builder: (_) {
        Widget? suffix;
        if (linkProgress != null) {
          suffix = Padding(
            padding: const EdgeInsets.all(10),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                // Spins while queued or until the server reports progress.
                value: linkProgress > 0 ? linkProgress : null,
                strokeWidth: 2,
                color: colors.brand,
              ),
            ),
          );
        } else if (search.isSearching) {
          suffix = const Padding(
            padding: EdgeInsets.all(10),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        } else if (_controller.text.isNotEmpty) {
          if (SearchModel.looksLikeLink(_controller.text)) {
            suffix = IconButton(
              icon: Icon(
                LucideIcons.download,
                color: colors.brand,
                size: AppIconSize.action,
              ),
              tooltip: tr.download,
              onPressed: _downloadLink,
            );
          } else {
            suffix = IconButton(
              icon: Icon(
                LucideIcons.x,
                color: colors.textSecondary,
                size: AppIconSize.action,
              ),
              tooltip: tr.clear,
              onPressed: _clear,
            );
          }
        }

        final field = TextField(
          controller: _controller,
          focusNode: _focus,
          onSubmitted: (_) => _submit(),
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: AppTextSize.body,
          ),
          decoration: InputDecoration(
            hintText: tr.searchHintDesktop,
            hintStyle: TextStyle(
              color: colors.textSecondary,
              fontSize: AppTextSize.body,
            ),
            prefixIcon: Icon(
              LucideIcons.search,
              color: colors.textSecondary,
              size: AppIconSize.topBar,
            ),
            suffixIcon: suffix,
            filled: true,
            fillColor: colors.textSecondary.withValues(alpha: 0.08),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide(
                color: colors.brand.withValues(alpha: 0.6),
                width: 1.5,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            isDense: true,
          ),
        );

        // While focused: the library's songs, recent searches and YouTube
        // Music suggestions for the typed text. Hidden for pasted URLs. Enter
        // searches the typed text; picking an entry plays or searches it.
        return SearchDropdownAnchor(
          focusNode: _focus,
          field: field,
          dropdownBuilder: (_, width) => ListenableBuilder(
            listenable: _controller,
            builder: (_, _) =>
                _dropdownClosed || SearchModel.looksLikeLink(_controller.text)
                ? const SizedBox.shrink()
                : SearchDropdown(
                    library: _library,
                    history: search.history,
                    suggestions: search.suggestions,
                    query: _controller,
                    width: width,
                    colors: colors,
                    highlighted: _highlighted,
                    onPlay: _play,
                    onSeeAll: _seeAll,
                    onSelected: (q) {
                      _controller.text = q;
                      _submit();
                    },
                  ),
          ),
        );
      },
    );
  }
}

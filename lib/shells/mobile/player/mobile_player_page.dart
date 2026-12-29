// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/ui/fit_column.dart';
import '../../../core/ui/marquee_text.dart';
import '../../../features/downloads/widgets/keep_button.dart';
import '../../../features/library/state/library_model.dart';
import '../../../features/library/widgets/song_menu_button.dart';
import '../../../features/player/state/lyrics_model.dart';
import '../../../features/player/state/player_state.model.dart';
import '../../../features/player/widgets/artwork_tint.dart';
import '../../../features/queue/state/queue_state.model.dart';
import '../../../features/queue/widgets/queue_view.widget.dart';
import '../../../features/player/widgets/lyrics_translate_button.dart';
import '../../../features/player/widgets/lyrics_view.dart';
import '../../../features/remote/widgets/devices_button.dart';
import '../../../features/streaming/stream_actions.dart';
import 'mobile_lyrics_page.dart';
import 'player_parts.dart';
import 'player_sheets.dart';

part 'mobile_player_lyrics.dart';
part 'mobile_player_pieces.dart';

/// The player on the phone, over the whole app: minimize, where the queue
/// came from and the song's ⋮ menu; the artwork; title, artist and the ♡
/// that keeps the song; progress; shuffle, previous, play / pause, next, repeat; the
/// sleep timer and the queue; and, scrolling down, a lyrics card that
/// opens them full screen. Its color comes from the artwork.
///
/// Swiping down on the top part (or the back button) minimizes it.
class MobilePlayerPage extends StatefulWidget {
  const MobilePlayerPage({super.key});

  /// The background's lightness (HCT tone), as the desktop player's.
  static const double tone = 30;

  /// How much of the lyrics card always shows under the player.
  static const double _lyricsPeek = 72;

  /// Below this, the player scrolls instead of shrinking further.
  static const double _minBodyHeight = 520;

  @override
  State<MobilePlayerPage> createState() => _MobilePlayerPageState();
}

/// What's open besides the controls: the lyrics or the queue. In landscape
/// it's the left panel; in portrait, the full lyrics page or the queue
/// sheet. Turning the phone carries it over to the other one.
enum _Pane { artwork, lyrics, queue }

class _MobilePlayerPageState extends State<MobilePlayerPage>
    with WidgetsBindingObserver {
  _Pane _pane = _Pane.artwork;

  /// The portrait page or sheet showing [_pane], while it's open.
  Route<void>? _route;

  Orientation? _orientation;
  Color _background = Colors.black;

  bool get _landscape => _orientation == Orientation.landscape;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _orientation ??= MediaQuery.orientationOf(context);
  }

  /// The phone turned. This comes before the frame that builds the new
  /// orientation, so that frame already has the page or sheet open (or
  /// closed). Not while building: closing one then leaves the player where
  /// that page had pushed it, a quarter of the screen to the left.
  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final size = View.of(context).physicalSize;
    if (size.isEmpty) return;
    final orientation = size.width > size.height
        ? Orientation.landscape
        : Orientation.portrait;
    if (_orientation == null || orientation == _orientation) return;
    _orientation = orientation;
    _carryOver();
  }

  /// After the phone turns: what was open goes where this orientation
  /// shows it.
  void _carryOver() {
    final route = _route;
    if (_landscape) {
      // Its page or sheet closes; the left panel already shows it.
      _route = null;
      if (route != null && route.isActive) {
        Navigator.of(context).removeRoute(route);
      }
    } else if (_pane != _Pane.artwork && route == null) {
      // The left panel's lyrics or queue are there already, as their page
      // or sheet.
      _openRoute(_pane, animate: false);
    }
  }

  /// Portrait: [pane]'s page or sheet. Closing it goes back to the artwork
  /// (unless it was closed because the phone turned).
  void _openRoute(_Pane pane, {bool animate = true}) {
    final Route<void> route = pane == _Pane.lyrics
        ? MobileLyricsPage.route(_background, animate: animate)
        : queueSheetRoute(context, animate: animate);
    _route = route;
    setState(() => _pane = pane);
    Navigator.of(context).push(route).then((_) {
      if (!mounted || !identical(_route, route)) return;
      setState(() {
        _route = null;
        _pane = _Pane.artwork;
      });
    });
  }

  /// Shows [pane]: on the left panel in landscape, as its page or sheet in
  /// portrait.
  void _open(_Pane pane) {
    if (pane == _Pane.artwork) return;
    if (_landscape) {
      setState(() => _pane = pane);
    } else {
      _openRoute(pane);
    }
  }

  /// Like [_open], but in landscape its button again goes back to the
  /// artwork.
  void _toggle(_Pane pane) {
    if (_landscape && _pane == pane) {
      setState(() => _pane = _Pane.artwork);
    } else {
      _open(pane);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Panes(
      pane: _pane,
      open: _open,
      toggle: _toggle,
      child: _buildPlayer(context),
    );
  }

  Widget _buildPlayer(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final art = context.select<PlayerStateModel, String?>(
      (p) => p.backgroundUrl,
    );
    final statusBar = MediaQuery.paddingOf(context).top;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return ArtworkTint(
      artPath: art,
      tone: MobilePlayerPage.tone,
      fallback: Color.lerp(colors.brand, colors.background, 0.7)!,
      builder: (bg) {
        _background = bg;
        return Material(
          color: bg,
          child: isLandscape
              ? SafeArea(
                  top: false,
                  // Exactly the screen, so it never scrolls: it's here so a
                  // pull down reaches the shell's player layer (which follows
                  // it and minimizes), as the portrait scroll does.
                  child: LayoutBuilder(
                    builder: (context, constraints) => ScrollConfiguration(
                      behavior: ScrollConfiguration.of(
                        context,
                      ).copyWith(overscroll: false),
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: SizedBox(
                          height: constraints.maxHeight,
                          child: Padding(
                            padding: EdgeInsets.only(top: statusBar),
                            child: _PlayerBody(background: bg),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              // The background goes under the status bar and the content
              // scrolls under it too (the bar's room is padding inside the
              // scroll), so the player moves as one piece.
              : SafeArea(
                  top: false,
                  child: LayoutBuilder(
                    // No stretch at the top: pulling down there moves the
                    // player (see the shell's player layer).
                    builder: (context, constraints) => ScrollConfiguration(
                      behavior: ScrollConfiguration.of(
                        context,
                      ).copyWith(overscroll: false),
                      child: SingleChildScrollView(
                        padding: EdgeInsets.only(top: statusBar),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // The player fills the screen but the top of the
                            // lyrics card, whatever the phone's height: the
                            // artwork takes what's left (smaller on short
                            // screens).
                            SizedBox(
                              height: math.max(
                                constraints.maxHeight -
                                    statusBar -
                                    MobilePlayerPage._lyricsPeek,
                                MobilePlayerPage._minBodyHeight,
                              ),
                              child: _PlayerBody(background: bg),
                            ),
                            _LyricsCard(background: bg),
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

/// What [_MobilePlayerPageState] has open, and how to open the rest.
class _Panes extends InheritedWidget {
  const _Panes({
    required this.pane,
    required this.open,
    required this.toggle,
    required super.child,
  });

  final _Pane pane;
  final void Function(_Pane) open;
  final void Function(_Pane) toggle;

  /// Rebuilds [context] when what's open changes.
  static _Panes of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Panes>()!;

  /// For a tap: no rebuilds.
  static _Panes read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Panes>()!;

  @override
  bool updateShouldNotify(_Panes old) => pane != old.pane;
}

/// The player's cards (the lyrics preview in portrait, the left panel's
/// lyrics and queue in landscape): a bit lighter than its [background].
Color _cardColor(Color background) =>
    Color.lerp(background, Colors.white, 0.1)!;
const double _cardRadius = 12;

/// What takes the artwork's place on the left panel in landscape, on a card
/// the size of the artwork: it sets it apart from the controls beside it.
class _PaneCard extends StatelessWidget {
  const _PaneCard({super.key, required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(_cardRadius),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

class _PlayerBody extends StatelessWidget {
  const _PlayerBody({required this.background});

  final Color background;

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    if (isLandscape) {
      final panes = _Panes.of(context);
      final pane = panes.pane;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left panel: artwork, lyrics or the queue, toggled by their
          // buttons, with minimize on its corner.
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: switch (pane) {
                      _Pane.lyrics => _PaneCard(
                        key: const ValueKey('lyrics'),
                        color: _cardColor(background),
                        child: Padding(
                          // The lines go by under the minimize button.
                          padding: const EdgeInsets.only(top: 56),
                          child: LyricsView(
                            fg: Colors.white,
                            accent: Colors.white,
                            sizes: const (
                              active: AppTextSize.lyricsPaneActive,
                              inactive: AppTextSize.lyricsPane,
                            ),
                            phone: true,
                            padding: const EdgeInsets.fromLTRB(18, 24, 18, 72),
                            fade: _cardColor(background),
                          ),
                        ),
                      ),
                      _Pane.queue => _PaneCard(
                        key: const ValueKey('queue'),
                        color: _cardColor(background),
                        child: const _QueuePane(),
                      ),
                      _Pane.artwork => const Padding(
                        key: ValueKey('artwork'),
                        padding: EdgeInsets.all(16),
                        child: _Artwork(),
                      ),
                    },
                  ),
                ),
                const Positioned(top: 22, left: 22, child: _MinimizeOnArt()),
                if (pane == _Pane.lyrics)
                  const Positioned(
                    top: 22,
                    right: 22,
                    child: LyricsTranslateButton(
                      color: Colors.white,
                      activeColor: playerAccent,
                    ),
                  ),
              ],
            ),
          ),
          // Controls: title, progress, transport, etc.
          // On a phone too short for all of it, it all shrinks together.
          Expanded(
            child: FitColumn(
              top: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _TopBar(minimize: false),
                  // The line being sung, unless the lyrics are already on
                  // the left; its room stays, so nothing moves or resizes
                  // when they're toggled.
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: pane == _Pane.lyrics
                        ? const SizedBox(height: _LyricLine.compactHeight)
                        : _LyricLine(
                            background: background,
                            height: _LyricLine.compactHeight,
                          ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 4, 8, 0),
                    child: _Titles(),
                  ),
                ],
              ),
              bottom: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 0),
                    child: PlayerProgress(),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(8, 4, 8, 0),
                    child: PlayerTransport(),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                    child: _BottomRow(
                      showLyrics: pane == _Pane.lyrics,
                      showQueue: pane == _Pane.queue,
                      onToggleLyrics: () => panes.toggle(_Pane.lyrics),
                      onToggleQueue: () => panes.toggle(_Pane.queue),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _TopBar(),
        // The artwork takes the room the rest leaves: as wide as the
        // screen on tall phones, smaller on short ones.
        const Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Center(
              child: AspectRatio(aspectRatio: 1, child: _Artwork()),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          child: _LyricLine(background: background),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 4, 12, 0),
          child: _Titles(),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 14, 24, 0),
          child: PlayerProgress(),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: PlayerTransport(),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: _BottomRow(),
        ),
      ],
    );
  }
}

/// The queue in the left panel, in landscape: compact rows to fit the short
/// height, and without the song playing (the controls beside it show it).
/// Its title sits beside the minimize button on the corner.
class _QueuePane extends StatelessWidget {
  const _QueuePane();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 48,
            child: Padding(
              padding: EdgeInsets.only(left: 66),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  tr.queue,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: AppTextSize.title,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: QueueView(
              showHeader: false,
              showClose: false,
              compact: true,
              showNowPlaying: false,
            ),
          ),
        ],
      ),
    );
  }
}

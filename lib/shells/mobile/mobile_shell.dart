// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/navigation/app_navigator.dart';
import '../../app/navigation/current_place.dart';
import '../../core/theme/custom_colors.dart';
import '../../features/handoff/widgets/handoff_card.dart';
import '../../features/updates/widgets/new_version_card.dart';
import '../../features/downloads/state/song_downloads.dart';
import '../../features/player/state/player_state.model.dart';
import '../../features/playlists/state/playlists_model.dart';
import '../../features/settings/settings.screen.dart';
import 'mini_player.dart';
import 'peeking_character.dart';
import 'player/mobile_player_page.dart';
import 'mobile_nav_bar.dart';
import 'views/mobile_home_view.dart';
import 'views/mobile_library_view.dart';
import 'views/mobile_playlist_view.dart';
import 'views/mobile_search_view.dart';

/// The app's layout on phones: the section on screen, the mini player
/// floating above the bottom tabs (Home, Search, Library). In landscape the
/// tabs and the mini player go in a panel on the left.
///
/// The sections, their data and the dialogs live in lib/features (shared
/// with the desktop layout); this file only arranges them. The system back
/// button walks the shared navigation history.
class MobileShell extends StatefulWidget {
  const MobileShell({super.key});

  /// Space between the mini player and the tabs, and around it.
  static const double miniGap = 8;

  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell> {
  late final AppNavigator _nav;
  late final CurrentPlace _place;
  late final PlaylistsModel _playlists;

  @override
  void initState() {
    super.initState();
    _nav = context.read<AppNavigator>();
    _place = context.read<CurrentPlace>()..addListener(_redraw);
    _playlists = context.read<PlaylistsModel>()..addListener(_redraw);
  }

  @override
  void dispose() {
    _place.removeListener(_redraw);
    _playlists.removeListener(_redraw);
    super.dispose();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  /// Each visit keeps its own scroll offset ([list] tells apart the lists
  /// a place can show).
  PageStorageKey<String> _scrollKey(String list) =>
      PageStorageKey('${list}_${_nav.current.id}');

  /// The tab a place belongs to: Settings opens from Home, Playlists live
  /// in Library.
  MobileTab get _tab => switch (_place.route) {
    AppRoute.home || AppRoute.settings => MobileTab.home,
    AppRoute.search => MobileTab.search,
    AppRoute.library || AppRoute.playlists => MobileTab.library,
  };

  void _openTab(MobileTab tab) => switch (tab) {
    MobileTab.home => _nav.goTo(AppRoute.home),
    // No query: the search page (recent searches).
    MobileTab.search => _nav.go(NavEntry(AppRoute.search)),
    MobileTab.library => _nav.goTo(AppRoute.library),
  };

  /// What the system back button does before leaving the app: minimize
  /// the player, then go back in the history.
  bool _canLeave(bool playerOpen) => !playerOpen && !_nav.canGoBack;

  void _onBack(bool didPop, Object? _) {
    if (didPop) return;
    final player = context.read<PlayerStateModel>();
    if (!player.isMinimized) {
      player.toggleMinimized();
    } else {
      _nav.back();
    }
  }

  void _openPlayer() {
    final player = context.read<PlayerStateModel>();
    if (player.isMinimized) player.toggleMinimized();
  }

  // Settings isn't laid out for the phone yet: it shows the desktop one.
  Widget _section() {
    switch (_place.route) {
      case AppRoute.home:
        return MobileHomeView(
          key: const ValueKey('home'),
          scrollKey: _scrollKey('home'),
        );
      // Songs and Playlists: one view (same key), so switching chips keeps
      // its state.
      case AppRoute.library:
        return MobileLibraryView(
          key: const ValueKey('library-tab'),
          showPlaylists: false,
          scrollKey: _scrollKey('library'),
        );
      case AppRoute.playlists:
        return _playlists.open != null
            ? MobilePlaylistView(
                key: const ValueKey('playlist'),
                scrollKey: _scrollKey('playlist'),
              )
            : MobileLibraryView(
                key: const ValueKey('library-tab'),
                showPlaylists: true,
                scrollKey: _scrollKey('playlists'),
              );
      case AppRoute.settings:
        return const SettingsScreen(key: ValueKey('settings'));
      case AppRoute.search:
        return MobileSearchView(
          key: const ValueKey('search'),
          scrollKey: _scrollKey('search'),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final hasTrack = context.select<PlayerStateModel, bool>(
      (p) => p.currentFile != null,
    );
    final downloads = context.select<SongDownloads, int>((d) => d.count);
    final playerOpen = context.select<PlayerStateModel, bool>(
      (p) => p.currentFile != null && !p.isMinimized,
    );
    // While typing, the keyboard gets the room of the tabs and the mini
    // player.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showMini = hasTrack && !typing;
    // The lists end above the mini player, so their last row can be seen;
    // messages float above it too.
    final miniRoom = showMini
        ? MiniPlayer.height + 2 * MobileShell.miniGap
        : 0.0;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final theme = Theme.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light icons on the dark app, under a see-through system bar.
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: colors.background,
      ),
      child: Theme(
        data: theme.copyWith(
          snackBarTheme: theme.snackBarTheme.copyWith(
            behavior: SnackBarBehavior.floating,
            insetPadding: isLandscape
                ? const EdgeInsets.fromLTRB(
                    MobileSidePanel.width + 16,
                    0,
                    16,
                    8,
                  )
                : EdgeInsets.fromLTRB(16, 0, 16, miniRoom + 8),
          ),
        ),
        child: PopScope(
          canPop: _canLeave(playerOpen),
          onPopInvokedWithResult: _onBack,
          child: Stack(
            children: [
              isLandscape
                  ? Scaffold(
                      backgroundColor: colors.background,
                      body: Row(
                        children: [
                          MobileSidePanel(
                            current: _tab,
                            onTap: _openTab,
                            searchBadge: downloads,
                            bottom: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const HandoffCard(),
                                if (showMini)
                                  MiniPlayerCard(onOpen: _openPlayer),
                              ],
                            ),
                          ),
                          Expanded(
                            // The panel already clears a cutout on the left:
                            // without this, rows would leave its room again.
                            child: Builder(
                              builder: (context) => MediaQuery.removePadding(
                                context: context,
                                removeLeft: true,
                                // The lists go down to the edge (they add the
                                // system's inset after their last row).
                                child: SafeArea(
                                  bottom: false,
                                  child: _section(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Scaffold(
                      backgroundColor: colors.background,
                      bottomNavigationBar: typing
                          ? null
                          : MobileNavBar(
                              current: _tab,
                              onTap: _openTab,
                              searchBadge: downloads,
                            ),
                      body: Stack(
                        children: [
                          Positioned.fill(
                            bottom: miniRoom,
                            child: SafeArea(bottom: false, child: _section()),
                          ),
                          Positioned(
                            left: MobileShell.miniGap,
                            right: MobileShell.miniGap,
                            bottom: MobileShell.miniGap,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Another device's music, to continue here.
                                const HandoffCard(),
                                const NewVersionCard(),
                                if (showMini)
                                  PeekingCharacter(
                                    child: MiniPlayer(onOpen: _openPlayer),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
              // The player slides up over everything (tabs, mini player)
              // and back down when minimized.
              _PlayerLayer(open: playerOpen),
            ],
          ),
        ),
      ),
    );
  }
}

/// The player over the shell: slides up when opened, down when minimized,
/// and follows the finger when pulled down from its top (scrolled all the
/// way up); let go far enough, or fast, and it minimizes.
/// Clamping scrolling that, while [frozen], turns every move into
/// overscroll: the list stays put and the player layer gets the moves.
class _PullPhysics extends ClampingScrollPhysics {
  const _PullPhysics(this.frozen, {super.parent});

  final bool Function() frozen;

  @override
  _PullPhysics applyTo(ScrollPhysics? ancestor) =>
      _PullPhysics(frozen, parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) =>
      frozen()
      ? value - position.pixels
      : super.applyBoundaryConditions(position, value);
}

class _PlayerLayer extends StatefulWidget {
  const _PlayerLayer({required this.open});

  final bool open;

  @override
  State<_PlayerLayer> createState() => _PlayerLayerState();
}

class _PlayerLayerState extends State<_PlayerLayer>
    with SingleTickerProviderStateMixin {
  /// Pulled this far (px) or flung this fast, it minimizes.
  static const double _closeDistance = 140;
  static const double _closeVelocity = 700;

  /// The top corners' rounding once it's moving down, reached after
  /// [_roundedAt] px of pull (or a bit into the minimize animation).
  static const double _cornerRadius = 16;
  static const double _roundedAt = 48;

  /// How far it's pulled down (px).
  double _drag = 0;

  /// What the current drag does, decided by its first move: pull the
  /// player down (it starts at the top, going down) or just scroll
  /// (anything else, until the finger lifts). Null before it moves.
  bool? _pulling;

  /// The player's scrolling: frozen while a drag pulls it, so every move of
  /// that drag goes to the player (it comes back up without scrolling).
  late final _physics = _PullPhysics(() => _pulling == true);

  late final AnimationController _snapBack =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 200),
      )..addListener(() {
        setState(() => _drag = _snapFrom * (1 - _snapBack.value));
      });
  double _snapFrom = 0;

  @override
  void didUpdateWidget(_PlayerLayer old) {
    super.didUpdateWidget(old);
    if (widget.open && !old.open) _drag = 0; // opens from the bottom again
  }

  @override
  void dispose() {
    _snapBack.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || !widget.open) return false;
    if (n is ScrollStartNotification) {
      _pulling = null;
    } else if (n is OverscrollNotification && n.dragDetails != null) {
      // Past the top: only a drag that began here, going down, pulls.
      _pulling ??= n.overscroll < 0;
      if (_pulling!) _pullBy(-n.overscroll);
    } else if (n is ScrollUpdateNotification && n.dragDetails != null) {
      _pulling ??= false; // the list moved first: this drag only scrolls
    } else if (n is ScrollEndNotification) {
      if (_pulling == true) _release(n.dragDetails?.primaryVelocity ?? 0);
      _pulling = null;
    }
    return false;
  }

  void _pullBy(double delta) {
    _snapBack.stop();
    setState(() => _drag = (_drag + delta).clamp(0, double.infinity));
  }

  /// Let go: minimizes if pulled far or fast enough, else springs back.
  void _release(double velocity) {
    if (_drag == 0) return;
    if (_drag > _closeDistance || velocity > _closeVelocity) {
      final player = context.read<PlayerStateModel>();
      if (!player.isMinimized) player.toggleMinimized();
    } else {
      _snapFrom = _drag;
      _snapBack.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: widget.open ? 0.0 : 1.0),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOutCubic,
      builder: (context, hidden, child) {
        if (hidden >= 1) return const SizedBox.shrink();
        final pulled = (_drag / _roundedAt).clamp(0.0, 1.0);
        final sliding = (hidden * 8).clamp(0.0, 1.0);
        final radius = _cornerRadius * (pulled > sliding ? pulled : sliding);
        return FractionalTranslation(
          translation: Offset(0, hidden),
          child: Transform.translate(
            offset: Offset(0, _drag),
            // Square at rest (no clipping cost), rounded on its way down.
            // Always the same widget, so the player keeps its state.
            child: ClipRRect(
              clipBehavior: radius == 0 ? Clip.none : Clip.antiAlias,
              borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
              child: child,
            ),
          ),
        );
      },
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(physics: _physics),
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: const MobilePlayerPage(),
        ),
      ),
    );
  }
}

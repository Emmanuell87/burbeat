// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/playlist.dart';
import '../../features/handoff/widgets/handoff_card.dart';
import '../../features/updates/widgets/new_version_card.dart';
import '../../features/search/models/search_result.dart';
import '../../core/models/song.dart';
import '../../core/platform/app_window.dart';
import '../../core/ui/window_strip.dart';
import '../../app/navigation/app_navigator.dart';
import '../../app/navigation/current_place.dart';
import '../../features/player/state/player_state.model.dart';
import '../../features/player/state/artwork_panel.model.dart';
import '../../features/player/state/immersive.model.dart';
import '../../features/player/widgets/player_view/immersive_scope.widget.dart';
import '../../features/queue/state/queue_panel.model.dart';
import '../../features/downloads/data/download_service.dart';
import '../../core/database/settings_service.dart';
import '../../core/platform/local_server.dart';
import '../../core/ui/min_width_box.dart';
import 'desktop_panels.dart';
import 'desktop_search_field.dart';
import 'desktop_sidebar.dart';
import 'desktop_top_bar.dart';
import 'history_shortcuts.dart';
import 'panel_sizing.dart';
import 'resize_handle.dart';
import '../../core/theme/custom_colors.dart';
import '../../core/utils/text_input_focus.dart';
import '../../features/library/state/library_model.dart';
import '../../features/playlists/state/playlists_model.dart';
import '../../features/search/state/search_model.dart';
import '../../features/downloads/state/song_downloads.dart';
import '../../features/downloads/widgets/download_actions.dart';
import '../../features/library/widgets/song_actions.dart';
import '../../features/library/widgets/library_view.dart';
import '../../features/playlists/widgets/playlists_view.dart';
import '../../features/playlists/widgets/playlist_detail_view.dart';
import '../../features/search/widgets/search_results_view.dart';
import '../../features/home/home_view.dart';
import '../../features/playlists/widgets/playlist_dialogs.dart';
import '../../features/queue/widgets/song_queue_menu.dart';
import '../../features/player/widgets/player_view/parts/artwork_pane.dart';
import '../../features/player/widgets/player_view/player_view.widget.dart';
import '../../features/queue/widgets/queue_peek_tab.widget.dart';
import '../../features/queue/widgets/queue_view.widget.dart';
import '../../features/settings/settings.screen.dart';
import '../../features/streaming/stream_actions.dart';

/// The app's layout on desktop: top bar (history arrows, search, import),
/// sidebar, the section on screen, the queue panel and the player bar.
///
/// The sections, their data and the dialogs live in lib/features (shared
/// with the mobile layout); this file only arranges them and keeps what's
/// specific to desktop: panel sizes, keyboard and mouse shortcuts.
class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key});

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  final _filterController = TextEditingController();
  final _scrollController = ScrollController();
  final _filterFocusNode = FocusNode();
  final _playlistFilterController = TextEditingController();
  final _playlistFilterFocusNode = FocusNode();

  late final DownloadService _downloader;
  late final QueuePanelModel _queuePanel;
  late final ArtworkPanelModel _artworkPanel;

  bool? _apiOnline;

  /// The library's songs, filter and sort (shared with the other shell).
  late final LibraryModel _library;

  /// The place on screen (it can trail [_nav] while a playlist loads).
  late final CurrentPlace _place;

  /// Where the user is, shared with the rest of the app. Its back/forward
  /// history moves with the arrows in the top bar, the mouse side buttons
  /// and Alt+Left/Right.
  late final AppNavigator _nav;

  /// Whether the search field has the keyboard focus.
  bool _searchFocused = false;

  /// Key for a list of the place on screen: each visit keeps its own scroll
  /// offset ([list] tells apart the lists a place can show).
  PageStorageKey<String> _scrollKey(String list) =>
      PageStorageKey('${list}_${_nav.current.id}');

  // Side panels (see PanelSizing): the sidebar has two fixed widths, the
  // queue is resizable.
  late final SettingsService _settings;

  /// Sidebar and queue sizes, and dragging their edges.
  late final DesktopPanels _panels;

  /// The playlists, their filter and sort, and the open one (shared with
  /// the other shell).
  late final PlaylistsModel _playlistsModel;

  /// Searching, recent searches and suggestions (shared with the other
  /// shell).
  late final SearchModel _search;

  @override
  void initState() {
    super.initState();
    _downloader = context.read<DownloadService>();
    _settings = context.read<SettingsService>();
    _nav = context.read<AppNavigator>();
    _place = context.read<CurrentPlace>()..addListener(_onPlaceChanged);
    _queuePanel = QueuePanelModel();
    final player = context.read<PlayerStateModel>();
    _panels = DesktopPanels(
      _settings,
      _queuePanel,
      hasTrack: () => player.currentFile != null,
    )..addListener(_onPanelsChanged);
    _artworkPanel = ArtworkPanelModel();
    _library = context.read<LibraryModel>()..addListener(_onLibraryChanged);
    _playlistsModel = context.read<PlaylistsModel>()
      ..addListener(_onLibraryChanged);
    _search = context.read<SearchModel>()..addListener(_onSearchChanged);
    _checkApiHealth();
    LocalServer.instance.state.addListener(_checkApiHealth);
    AppWindow.instance.hasStrip.addListener(_onStripChanged);
    _filterFocusNode.addListener(_onAnyTextFocusChange);
    _playlistFilterFocusNode.addListener(_onAnyTextFocusChange);
  }

  Future<void> _checkApiHealth() async {
    // The app's own server, starting: it tells when it's on.
    if (LocalServer.instance.state.value == LocalServerState.starting) {
      if (mounted) setState(() => _apiOnline = null);
      return;
    }
    final online = await _downloader.checkHealth();
    if (!mounted) return;
    setState(() => _apiOnline = online);
  }

  /// The library or the playlists changed: redraw.
  void _onLibraryChanged() {
    if (mounted) setState(() {});
  }

  // Dialogs and song actions live in their features; these pass the
  // screen's context (it outlives the dialogs, unlike a list row's).
  Future<void> _showAddToPlaylistDialog(Song song) =>
      showAddToPlaylistDialog(context, song);

  /// A search started or finished: redraw (its results are on its visit).
  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _downloadFromResult(SearchResult result) => downloadWithMessage(
    context,
    SongDownloads.linkFor(result.youtubeId),
    song: result,
  );

  void _navigate(AppRoute route) => _nav.goTo(route);

  /// The library filtered by [text], from the top.
  void _seeInLibrary(String text) {
    _filterController.text = text;
    _library.setFilter(text);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    _nav.goTo(AppRoute.library);
  }

  /// A new place is on screen: redraw.
  void _onPlaceChanged() {
    if (mounted) setState(() {});
  }

  /// The history only moves while its arrows are on screen: not with the
  /// player open, nor under a dialog or menu.
  bool get _canNavigate =>
      mounted &&
      (ModalRoute.of(context)?.isCurrent ?? true) &&
      context.read<PlayerStateModel>().isMinimized;

  void _onAnyTextFocusChange() {
    setTextFieldFocused(
      _searchFocused ||
          _filterFocusNode.hasFocus ||
          _playlistFilterFocusNode.hasFocus,
    );
  }

  @override
  void dispose() {
    LocalServer.instance.state.removeListener(_checkApiHealth);
    AppWindow.instance.hasStrip.removeListener(_onStripChanged);
    _place.removeListener(_onPlaceChanged);
    _search.removeListener(_onSearchChanged);
    _library.removeListener(_onLibraryChanged);
    _playlistsModel.removeListener(_onLibraryChanged);
    _filterFocusNode.removeListener(_onAnyTextFocusChange);
    _playlistFilterFocusNode.removeListener(_onAnyTextFocusChange);
    _filterFocusNode.dispose();
    _playlistFilterFocusNode.dispose();
    _filterController.dispose();
    _playlistFilterController.dispose();
    _scrollController.dispose();
    _panels.dispose();
    _queuePanel.dispose();
    super.dispose();
  }

  Widget _buildLibraryContent(CustomColors colors) {
    return Padding(
      key: const ValueKey('library'),
      padding: const EdgeInsets.only(top: 12),
      child: LibraryView(
        filterController: _filterController,
        filterFocusNode: _filterFocusNode,
        scrollKey: _scrollKey('library'),
        scrollController: _scrollController,
        shortcutEnabled: () => _canNavigate,
      ),
    );
  }

  Widget _buildSearchContent(CustomColors colors) {
    return Padding(
      key: const ValueKey('search'),
      padding: const EdgeInsets.only(top: 12),
      // Still loading: the field shows the spinner.
      child: _place.entry.searchResults != null
          ? SearchResultsView(
              query: _place.entry.searchQuery ?? '',
              results: _place.entry.searchResults!,
              collection: _place.entry.searchCollection,
              onDownload: _downloadFromResult,
              scrollKey: _scrollKey('search'),
            )
          : const SizedBox.expand(),
    );
  }

  Widget _buildPlaylistsContent(CustomColors colors) {
    return Padding(
      key: const ValueKey('playlists'),
      // An open playlist's color band reaches the panel's top.
      padding: EdgeInsets.only(top: _playlistsModel.open != null ? 0 : 12),
      child: _playlistsModel.open != null
          ? PlaylistDetailView(scrollKey: _scrollKey('playlist'))
          : PlaylistsView(
              filterController: _playlistFilterController,
              filterFocusNode: _playlistFilterFocusNode,
              scrollKey: _scrollKey('playlists'),
              shortcutEnabled: () => _canNavigate,
            ),
    );
  }

  Widget _buildCurrentRoute(CustomColors colors) {
    switch (_place.route) {
      case AppRoute.home:
        return Padding(
          key: const ValueKey('home'),
          padding: const EdgeInsets.only(top: 12),
          child: HomeView(scrollKey: _scrollKey('home')),
        );
      case AppRoute.library:
        return _buildLibraryContent(colors);
      case AppRoute.playlists:
        return _buildPlaylistsContent(colors);
      case AppRoute.settings:
        return const SettingsScreen(key: ValueKey('settings'));
      case AppRoute.search:
        return _buildSearchContent(colors);
    }
  }

  double get _windowWidth => MediaQuery.sizeOf(context).width;

  /// The window's buttons came or went (full screen).
  void _onStripChanged() {
    if (mounted) setState(() {});
  }

  void _onPanelsChanged() {
    if (mounted) setState(() {});
  }

  ResizeHandle _resizeHandle(
    CustomColors colors, {
    required VoidCallback onDragStart,
    required ValueChanged<double> onDrag,
    required VoidCallback onReset,
    bool enabled = true,
  }) => ResizeHandle(
    onDragStart: onDragStart,
    onDrag: onDrag,
    onDragEnd: _panels.save,
    onReset: onReset,
    activeColor: colors.brand,
    enabled: enabled,
  );

  /// A panel card (content, queue): rounded, on the window background. A
  /// Material so list items keep their hover/splash ink.
  Widget _panelCard(CustomColors colors, {required Widget child}) => Material(
    color: colors.panel,
    borderRadius: BorderRadius.circular(PanelSizing.cardRadius),
    clipBehavior: Clip.antiAlias,
    child: child,
  );

  bool _handleQueueMenu(String value, Song song) =>
      handleQueueMenu(context, value, song);

  /// Actions of the expanded player's song menu.
  PlayerMenuActions get _playerMenuActions => PlayerMenuActions(
    addToQueue: (song) => _handleQueueMenu('queue', song),
    addToPlaylist: _showAddToPlaylistDialog,
    removeFromPlaylist: _showRemoveFromPlaylistDialog,
    editMetadata: _showEditMetaDialog,
    addToLibrary: (song) => addToLibrary(context, song),
    download: (song) => downloadStreamedSong(context, song),
  );

  Future<void> _showRemoveFromPlaylistDialog(
    Song song,
    List<Playlist> playlists,
  ) => showRemoveFromPlaylistDialog(context, song, playlists);

  Future<void> _showEditMetaDialog(Song song) => editSongMeta(context, song);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;

    return HistoryShortcuts(
      enabled: () => _canNavigate,
      child: ChangeNotifierProvider<ArtworkPanelModel>.value(
        value: _artworkPanel,
        child: ChangeNotifierProvider<QueuePanelModel>.value(
          value: _queuePanel,
          child: Consumer<QueuePanelModel>(
            builder: (ctx, panel, __) => Scaffold(
              body: ImmersiveScope(
                child: PlayerView(
                  child: Consumer2<PlayerStateModel, ImmersiveModel>(
                    builder: (_, player, immersive, __) {
                      // A closed queue leaves its peek tab; with nothing in
                      // the player (no player bar) there's no queue at all.
                      final queueVisible = _panels.showsQueue;
                      final peek = _panels.showsPeek;
                      final layout = _panels.resolve(
                        MediaQuery.sizeOf(ctx).width,
                      );
                      final queueWidth = layout.queueWidth;
                      // What the right side takes beside the content: the queue
                      // with its handle, or the peek tab at rest.
                      final rightWidth = queueVisible
                          ? ResizeHandle.hitWidth + queueWidth
                          : peek
                          ? PanelSizing.gap + QueuePeekTab.restWidth
                          : 0.0;

                      // The top bar spans the whole window; sidebar, content and
                      // the room for the queue sit below it.
                      final shell = Column(
                        children: [
                          DesktopTopBar(
                            onBack: _nav.canGoBack ? _nav.back : null,
                            onForward: _nav.canGoForward ? _nav.forward : null,
                            onImport: () => importFileWithMessage(context),
                            search: DesktopSearchField(
                              onFocusChange: (focused) {
                                _searchFocused = focused;
                                _onAnyTextFocusChange();
                              },
                              onSeeInLibrary: _seeInLibrary,
                            ),
                          ),
                          Expanded(
                            // Panels are cards with a gap around them; the
                            // gaps between them hold the resize handles.
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                PanelSizing.gap,
                                0,
                                PanelSizing.gap,
                                PanelSizing.gap,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  DesktopSidebar(
                                    width: layout.sidebarWidth,
                                    expanded: layout.sidebarExpanded,
                                    currentRoute: _place.route,
                                    apiOnline: _apiOnline,
                                    onToggle: () =>
                                        _panels.toggleSidebar(_windowWidth),
                                    onNavigate: _navigate,
                                  ),
                                  _resizeHandle(
                                    colors,
                                    onDragStart: () =>
                                        _panels.startSidebarDrag(_windowWidth),
                                    onDrag: (dx) =>
                                        _panels.dragSidebar(dx, _windowWidth),
                                    onReset: () =>
                                        _panels.resetSidebar(_windowWidth),
                                  ),
                                  // Never squeezed below its minimum, not even for
                                  // the frames the sidebar is animating closed.
                                  Expanded(
                                    child: _panelCard(
                                      colors,
                                      child: MinWidthBox(
                                        minWidth: PanelSizing.contentMin,
                                        child: Stack(
                                          children: [
                                            Positioned.fill(
                                              child: _buildCurrentRoute(colors),
                                            ),
                                            // Another device's music, to
                                            // continue here, over the bottom.
                                            Positioned(
                                              left: 12,
                                              right: 12,
                                              bottom: 4,
                                              child: Center(
                                                child: ConstrainedBox(
                                                  constraints: BoxConstraints(
                                                    maxWidth: 560,
                                                  ),
                                                  child: Column(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      HandoffCard(),
                                                      NewVersionCard(),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Room for the queue / peek tab. They are drawn on
                                  // their own layer (below) so they stay put while
                                  // the player opens and can then take the full
                                  // height.
                                  SizedBox(width: rightWidth),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );

                      // On the whole screen the player goes under its bar,
                      // but not the queue.
                      final barHeight = immersive.isOn && !immersive.isHidden
                          ? PlayerView.barHeight(ctx)
                          : 0.0;

                      // The window's buttons, over the top right corner.
                      final windowButtons = AppWindow.instance.hasStrip.value;

                      return TweenAnimationBuilder<double>(
                        tween: Tween(end: player.isMinimized ? 0.0 : 1.0),
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOutCubic,
                        builder: (context, t, _) => TweenAnimationBuilder<double>(
                          tween: Tween(end: barHeight),
                          duration: immersive.isOn
                              ? ImmersiveFade.duration
                              : Duration.zero,
                          curve: Curves.easeInOut,
                          builder: (context, barHeight, _) {
                            // Below the top bar normally; as the player opens the
                            // top bar slides away and the right side grows into
                            // its place, unless the window's buttons are there.
                            final rightTop = windowButtons
                                ? DesktopTopBar.height
                                : DesktopTopBar.height +
                                      (PanelSizing.gap - DesktopTopBar.height) *
                                          t;
                            // The player covers everything left of the right side
                            // (and its outer margin); on the whole screen, or
                            // with the window's buttons over it, also what's
                            // under the peek tab.
                            final rightRoom = rightWidth == 0
                                ? 0.0
                                : rightWidth + PanelSizing.gap;
                            final underPeek =
                                peek && (immersive.isOn || windowButtons);
                            final playerRight = underPeek ? 0.0 : rightRoom;
                            // Keys: these layers come and go; without them a new
                            // layer would take over another one's state (e.g. the
                            // queue would be rebuilt each time the player opens).
                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                // Shell, pushed up by the player as it opens.
                                FractionalTranslation(
                                  key: const ValueKey('shell'),
                                  translation: Offset(0, -t),
                                  child: shell,
                                ),
                                // With the player open, above the queue.
                                if (t > 0)
                                  const Positioned(
                                    key: ValueKey('drag'),
                                    left: 0,
                                    top: 0,
                                    right: 0,
                                    height: DesktopTopBar.height,
                                    child: WindowDragArea(),
                                  ),
                                if (t > 0)
                                  Positioned(
                                    key: const ValueKey('player'),
                                    left: 0,
                                    top: 0,
                                    bottom: 0,
                                    right: playerRight,
                                    child: FractionalTranslation(
                                      translation: Offset(0, 1 - t),
                                      child: ArtworkPane(
                                        menuActions: _playerMenuActions,
                                        coveredRight: underPeek ? rightRoom : 0,
                                      ),
                                    ),
                                  ),
                                if (queueVisible)
                                  Positioned(
                                    key: const ValueKey('queue'),
                                    top: rightTop,
                                    bottom: PanelSizing.gap + barHeight,
                                    right: PanelSizing.gap,
                                    width: rightWidth,
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        _resizeHandle(
                                          colors,
                                          onDragStart: _panels.startQueueDrag,
                                          onDrag: (dx) => _panels.dragQueue(
                                            dx,
                                            _windowWidth,
                                          ),
                                          onReset: _panels.resetQueue,
                                          // Locked when it could only move a few px.
                                          enabled: _panels.queueCanResize(
                                            MediaQuery.sizeOf(ctx).width,
                                          ),
                                        ),
                                        SizedBox(
                                          // Resolved every build together with the
                                          // sidebar: a smaller window may no longer
                                          // fit the saved width.
                                          width: queueWidth,
                                          child: _panelCard(
                                            colors,
                                            child: const QueueView(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                // Grows over the content on hover, so the layout
                                // never shifts. Reaches the window's edge (over
                                // the outer margin): no gap where the hover drops.
                                if (peek)
                                  Positioned(
                                    key: const ValueKey('peek'),
                                    top: rightTop,
                                    bottom: PanelSizing.gap + barHeight,
                                    right: 0,
                                    child: ImmersiveFade(
                                      child: QueuePeekTab(
                                        edgeWidth: PanelSizing.gap,
                                        peekWidth: _panels.peekWidth,
                                        onOpen: _queuePanel.show,
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

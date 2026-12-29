// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/app/navigation/app_navigator.dart';
import 'package:burbeat/app/navigation/current_place.dart';
import 'package:burbeat/core/database/database.service.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/core/ui/window_strip.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/state/song_downloads.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/metrics/data/play_log.dart';
import 'package:burbeat/features/metrics/state/listening_model.dart';
import 'package:burbeat/features/player/state/lyrics_model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/playlists/state/playlists_model.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/search/state/search_model.dart';
import 'package:burbeat/features/streaming/stream_songs.dart';
import 'package:burbeat/features/updates/state/new_version.dart';
import 'package:burbeat/shells/desktop/desktop_shell.dart';
import 'package:burbeat/shells/mobile/mobile_shell.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A player with a song loaded, without the audio engine.
class FakePlayer extends ChangeNotifier implements PlayerStateModel {
  FakePlayer({required this.isMinimized, this.isPlaying = false});

  @override
  bool isMinimized;
  @override
  void toggleMinimized() {
    isMinimized = !isMinimized;
    notifyListeners();
  }

  @override
  String? id;
  @override
  String? get currentFile => 'song.m4a';
  @override
  bool get sleepAtTrackEnd => false;
  @override
  Duration? get sleepRemaining => null;
  @override
  bool isPlaying;

  /// Another song, or a pause.
  void change({String? id, bool? playing}) {
    this.id = id ?? this.id;
    isPlaying = playing ?? isPlaying;
    notifyListeners();
  }

  @override
  bool get isLoading => false;
  @override
  String? get backgroundUrl => null;
  @override
  String? get title => 'Now playing';
  @override
  String? get author => 'Its artist';
  @override
  double get volume => 0.5;
  @override
  Duration get duration => const Duration(minutes: 4);
  @override
  Duration get position => const Duration(minutes: 1);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Lyrics already found, on their second line.
class _FakeLyrics extends ChangeNotifier implements LyricsModel {
  @override
  final lines = [
    // Enough for the line being sung to need scrolling.
    for (var i = 0; i < 15; i++)
      LyricLine(
        time: Duration(milliseconds: i),
        text: 'Before $i',
      ),
    LyricLine(time: Duration(seconds: 1), text: 'Line one'),
    LyricLine(time: Duration(seconds: 5), text: 'Line two'),
    LyricLine(time: Duration(seconds: 9), text: 'Line three'),
    for (var i = 0; i < 15; i++)
      LyricLine(
        time: Duration(seconds: 10 + i),
        text: 'After $i',
      ),
  ];
  @override
  bool translating = false;
  @override
  List<String>? translation;
  @override
  TranslationStatus translationStatus = TranslationStatus.none;
  @override
  LyricsStatus get status => LyricsStatus.found;
  @override
  int get currentIndex => 16;
  @override
  bool get synced => true;
  @override
  int get seekCount => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Notes what the screens ask of the queue.
class FakeQueue extends ChangeNotifier implements QueueStateModel {
  final calls = <String>[];

  @override
  Song? current;
  @override
  bool get shuffleEnabled => false;
  @override
  RepeatMode get repeatMode => RepeatMode.off;
  @override
  QueueSource? get playingFrom => (kind: 'Library', name: 'Songs');
  @override
  List<Song> get baseActive => const [];
  @override
  List<Song> get upNext => const [];
  @override
  int get baseIndex => 0;
  @override
  Song? next({bool userInitiated = true}) {
    calls.add('next');
    return null;
  }

  @override
  Song? previous() {
    calls.add('previous');
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = invocation.memberName;
    if (name == #setBaseQueue) {
      calls.add(
        'play ${(invocation.positionalArguments.first as List).length}',
      );
      return null;
    }
    return super.noSuchMethod(invocation);
  }
}

class _NoApi implements DownloadService {
  @override
  Future<bool> checkHealth() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Songs heard by streaming, without covers.
class _Streams implements StreamSongs {
  @override
  Future<String?> keptCoverFor(String youtubeId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The whole phone layout over a small library (12 songs; the playlist
/// "Road trip" with all of them, and three empty ones) in its own database.
class PhoneShell {
  PhoneShell._(this.settings, this.library, this.playlists)
    : listening = ListeningModel(log: PlayLog(), library: library);

  final SettingsService settings;
  final LibraryModel library;
  final PlaylistsModel playlists;

  /// Nothing listened to yet, unless a test writes plays down.
  final ListeningModel listening;
  final queue = FakeQueue();
  late AppNavigator nav;
  late FakePlayer player;

  /// The A55's screen in logical pixels, lying down and standing.
  static const landscape = Size(832, 384);
  static const portrait = Size(384, 832);

  /// Call it from setUpAll (it uses the disk).
  static Future<PhoneShell> create() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('burbeat_shell_unit_');
    await databaseFactory.setDatabasesPath(dir.path);
    final db = DatabaseService();
    final settings = await SettingsService.open(await db.database);
    await settings.setSearchHistory(['first search', 'second search']);
    for (var i = 12; i >= 1; i--) {
      await db.insertSong(
        Song(
          youtubeId: 'song_${'$i'.padLeft(6, '0')}',
          title: 'Song $i',
          author: 'Artist $i',
          filePath: 'C:/none/$i.m4a',
        ),
      );
    }
    final library = LibraryModel(settings, db: db);
    await library.load();
    final playlists = PlaylistsModel(settings, db: db);
    for (final name in ['Rock', 'Study', 'Party', 'Road trip']) {
      final p = await playlists.create(name);
      if (name != 'Road trip') continue;
      for (final s in library.songs) {
        await playlists.addSong(p.id!, s.id!);
      }
    }
    await playlists.load();
    return PhoneShell._(settings, library, playlists);
  }

  /// Turns the phone to [size]; lying down, with the camera cutout on the
  /// left.
  static void turn(WidgetTester tester, Size size) {
    const ratio = 2.0;
    final lying = size.width > size.height;
    tester.view.devicePixelRatio = ratio;
    tester.view.physicalSize = size * ratio;
    tester.view.padding = FakeViewPadding(
      left: lying ? 31 * ratio : 0,
      top: 36 * ratio,
      bottom: 24 * ratio,
    );
    tester.view.viewPadding = tester.view.padding;
  }

  /// Shows the app at [size], with the player minimized or open; with
  /// [desktop], the PC's layout.
  Future<void> show(
    WidgetTester tester, {
    Size size = landscape,
    AppRoute route = AppRoute.library,
    bool playerOpen = false,
    bool playing = false,
    bool desktop = false,
    NewVersion? newVersion,
  }) async {
    if (desktop) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
    } else {
      turn(tester, size);
    }
    addTearDown(tester.view.reset);
    queue.calls.clear();
    nav = AppNavigator(start: route);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerStateModel>(
            create: (_) => player = FakePlayer(
              isMinimized: !playerOpen,
              isPlaying: playing,
            ),
          ),
          Provider<DownloadService>.value(value: _NoApi()),
          Provider.value(value: settings),
          Provider<StreamSongs>.value(value: _Streams()),
          ChangeNotifierProvider<QueueStateModel>.value(value: queue),
          ChangeNotifierProvider<LyricsModel>(create: (_) => _FakeLyrics()),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: listening),
          ChangeNotifierProvider.value(value: playlists),
          ChangeNotifierProvider.value(value: nav),
          ChangeNotifierProvider(create: (_) => CurrentPlace(nav, playlists)),
          ChangeNotifierProvider(
            create: (_) =>
                SearchModel(api: _NoApi(), settings: settings, nav: nav),
          ),
          ChangeNotifierProvider(
            create: (_) => SongDownloads(_NoApi(), library),
          ),
          ChangeNotifierProvider<NewVersion?>.value(value: newVersion),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.theme.copyWith(
            platform: desktop ? TargetPlatform.windows : TargetPlatform.android,
          ),
          builder: desktop
              ? (_, child) => WindowButtonsOver(child: child!)
              : null,
          home: desktop ? const DesktopShell() : const MobileShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Opens a playlist (its songs are read from the disk).
  Future<void> openPlaylist(WidgetTester tester, String name) async {
    final id = playlists.playlists.firstWhere((p) => p.name == name).id;
    await tester.runAsync(() async {
      nav.go(NavEntry(AppRoute.playlists, playlistId: id));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
  }
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/player/data/audio/audio_focus.dart';
import 'package:burbeat/features/player/data/audio/media_kit_audio_handler.dart';
import 'package:burbeat/features/player/data/audio/mpv_hot_restart_guard.dart';
import 'package:burbeat/features/player/data/audio/windows_smtc_bridge.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/core/utils/logging.dart';
import 'package:burbeat/core/utils/cpu_probe.dart';
import 'package:burbeat/core/platform/app_licenses.dart';
import 'package:burbeat/core/platform/local_server.dart';
import 'package:burbeat/features/player/data/audio/mpv_platform_options.dart';
import 'package:burbeat/features/player/data/audio/mpv_tuning.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:media_kit/media_kit.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'app/navigation/app_navigator.dart';
import 'app/navigation/current_place.dart';
import 'features/backup/state/library_backup_model.dart';
import 'features/library/state/library_model.dart';
import 'features/playlists/state/playlists_model.dart';
import 'features/search/state/search_model.dart';
import 'core/models/song.dart';
import 'features/downloads/state/song_downloads.dart';
import 'features/downloads/state/songs_folder.dart';
import 'shells/desktop/desktop_shell.dart';
import 'shells/desktop/mini_player.dart';
import 'shells/mobile/mobile_shell.dart';
import 'features/player/state/lyrics_model.dart';
import 'features/player/state/player_state.model.dart';
import 'features/player/state/loudness_book.dart';
import 'core/platform/app_rest.dart';
import 'core/platform/app_window.dart';
import 'core/platform/form_factor.dart';
import 'core/ui/debug_phone_preview.dart';
import 'core/database/database.service.dart';
import 'core/database/database_location.dart';
import 'core/database/library_files.dart';
import 'core/network/api_client.dart';
import 'core/network/pc_finder.dart';
import 'core/ui/debug_window_size.dart';
import 'features/downloads/data/download_service.dart';
import 'features/downloads/data/storage_paths.dart';
import 'features/player/data/lyrics_service.dart';
import 'core/platform/network_watch.dart';
import 'features/downloads/state/downloads_upgrade.dart';
import 'features/settings/state/playback_settings.dart';
import 'features/streaming/keep_playing.dart';
import 'features/streaming/song_rescue.dart';
import 'features/streaming/stream_songs.dart';
import 'features/sync/state/library_sync.dart';
import 'features/handoff/state/handoff.dart';
import 'features/remote/state/remote_control.dart';
import 'features/updates/state/new_version.dart';
import 'features/metrics/data/play_log.dart';
import 'features/metrics/state/listening_model.dart';
import 'features/metrics/state/play_tracker.dart';
import 'core/database/settings_service.dart';

import 'core/config/app_config.dart';
import 'core/l10n/language.dart';
import 'core/ui/message_bar.dart';
import 'core/ui/window_strip.dart';

late final AudioHandler audioHandler;
WindowsSmtcBridge? _smtcBridge;
Completer<void>? _audioInitCompleter;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAppLicenses();
  await initFileLog();
  logI('app start');
  await AppWindow.instance.init(); // desktop fullscreen (F11 / Esc)
  await _initPlatformAndMediaKit();
  await _initDatabase();
  final settings = await SettingsService.load();
  AppLanguage.load(settings);
  await _prepareLibraryFiles(settings);
  // The server that comes with the app, if it does and it's the one in use.
  await LocalServer.instance.look();
  settings.ownServer = Platform.isAndroid && LocalServer.instance.comesWithApp;
  unawaited(LocalServer.instance.start(settings.apiUrl));
  await LocalServer.instance.placing; // the addresses made from here on
  AppWindow.instance.remember(settings);

  final downloadService = await _initDownloadService(settings);
  final playerState = PlayerStateModel(settings: settings);
  final queueState = QueueStateModel(playerState, settings: settings);
  playerState.attachQueue(queueState);
  playerState.waitToOpen = (url) => switch (Uri.tryParse(url)) {
    final u? when ApiClient.isServer(u, settings.apiUrl) =>
      LocalServer.instance.starting,
    _ => null,
  };
  final library = LibraryModel(settings);
  final libraryLoaded = library.load();
  final playlists = PlaylistsModel(settings)..load();
  final songsFolder = Platform.isWindows
      ? SongsFolder(
          settings: settings,
          library: library,
          playlists: playlists,
          inUse: () => {playerState.currentFile, playerState.backgroundUrl},
        )
      : null;
  unawaited(songsFolder?.cleanUp());
  // The library shared with the PC (pairing, syncing both ways).
  final librarySync = LibrarySync(
    settings: settings,
    library: library,
    playlists: playlists,
    finder: PcFinder(),
  );
  // Settings' playback and quality choices; on Android, whether the phone
  // is on mobile data now.
  final playback = PlaybackSettings(
    settings,
    network: Platform.isAndroid ? NetworkWatch.android() : null,
  );
  // A phone's app out of sight, with nothing playing: it rests.
  final rest = Platform.isAndroid
      ? (AppRest(player: playerState, isPlaying: () => playerState.isPlaying)
          ..start())
      : null;
  // Every song at the same loudness: each one's gain, measured by the PC
  // (or by this phone, with its own server).
  final loudness = LoudnessBook(
    settings: settings,
    isOn: () => settings.ownServer || librarySync.isOn,
    isPc: () => settings.ownServer || librarySync.role == SyncRole.pc,
    onlyHere: () => settings.ownServer,
    onScreen: () => rest?.isVisible ?? true,
    onPc: (id) => settings.ownServer && librarySync.audioUrl(id) != null,
  );
  await loudness.load();
  // Streamed songs play from the server; the next one is fetched ahead.
  final streamSongs = StreamSongs(
    settings: settings,
    library: library,
    prefs: playback,
  );
  streamSongs.fromPc = librarySync.sourceFor;
  librarySync.coverFor = streamSongs.keptCoverFor;
  queueState
    ..mediaFor = streamSongs.mediaFor
    ..onUpcoming = (next) {
      // Measured before it plays (streamed ones as they're fetched ahead).
      loudness.wantId(next.youtubeId);
      if (next.isStream &&
          playback.canStream &&
          librarySync.audioUrl(next.youtubeId) == null) {
        streamSongs.prefetch(next.youtubeId);
      }
    };
  KeepPlaying(queue: queueState, prefs: playback, streams: streamSongs);
  // The PC isn't answering: its songs (and streams, if they go through it)
  // are skipped, or not opened when picked, with a word why; and one that
  // gives no sound in a few seconds is checked, and skipped if it's that.
  // A phone with its own server plays them from YouTube instead. On mobile
  // data with streaming off there, so is every song that isn't here.
  queueState
    ..outOfReach = (song) {
      if (!librarySync.outOfReach(song, canStream: playback.canStream)) {
        return false;
      }
      final file = library.fileOf(song.youtubeId);
      return file == null || file.startsWith(Song.streamPrefix);
    }
    ..onOutOfReach = (song, {required skipped}) {
      final text = !playback.canStream
          ? tr.mobileStreamingOff
          : skipped
          ? tr.pcAwaySkipped(song.title)
          : librarySync.isOnPc(song.youtubeId)
          ? tr.pcAwayOnlyThere
          : tr.pcAwayStreaming;
      appMessenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
      if (!skipped) unawaited(librarySync.checkPc()); // back, it shows
    };
  // One that gives no sound is got going again, or told why it can't.
  SongRescue(
    player: playerState,
    queue: queueState,
    sync: librarySync,
    ownServer: () => settings.ownServer,
    whyNot: streamSongs.whyNot,
    onGivenUp: (title, serverOn, why) {
      final song = title == null ? tr.thisSong : '"$title"';
      appMessenger.currentState
        ?..clearSnackBars()
        ..showSnackBar(
          messageBar(
            why?.message(title) ??
                (serverOn ? tr.couldntPlayNow(song) : tr.couldntPlay(song)),
          ),
        );
    },
  );
  // "Continue here": what another paired device plays, at the same second.
  final handoff = Handoff(
    settings: settings,
    isOn: () => librarySync.isOn,
    onSyncChange: librarySync,
    player: playerState,
    queue: queueState,
    library: library,
    coverFor: streamSongs.coverOf,
  );
  handoff.continuedElsewhere.listen(
    (name) => appMessenger.currentState?.showSnackBar(
      SnackBar(content: Text(tr.continuedOn(name))),
    ),
  );
  // Remote control: play on another device, and do here what one says.
  final remote = RemoteControl(
    settings: settings,
    isOn: () => librarySync.isOn,
    player: playerState,
    queue: queueState,
    handoff: handoff,
    awake: () => rest?.awake ?? Future.value(),
  );
  var resting = false;
  rest?.addListener(() {
    if (rest.isVisible) loudness.syncChanged(); // goes on measuring
    if (rest.isResting == resting) return;
    resting = rest.isResting;
    logI(resting ? '[App] resting' : '[App] awake');
    handoff.rest(resting);
    unawaited(librarySync.rest(resting));
  });
  remote.notices.listen(
    (text) => appMessenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text))),
  );
  playerState.gainFor = (id) => playback.normalizeVolume
      ? loudness.gainFor(id, level: playback.loudness.lufs)
      : 0;
  var normalizing = (playback.normalizeVolume, playback.loudness);
  playerState.soundEndsFor = (id) =>
      playback.skipSilence ? loudness.endsOf(id) : null;
  var skipping = playback.skipSilence;
  var network = (playback.onMobileData, playback.canStream);
  playback.addListener(() {
    // Whether the next one can play, and from where, may have changed.
    final networkNow = (playback.onMobileData, playback.canStream);
    if (networkNow != network) {
      network = networkNow;
      queueState.syncPreload();
      // Home again, or away: the PC may be somewhere else.
      if (!resting) unawaited(librarySync.syncNow());
    }
    if (playback.skipSilence != skipping) {
      skipping = playback.skipSilence;
      playerState.refreshEnds();
    }
    final now = (playback.normalizeVolume, playback.loudness);
    if (now == normalizing) return;
    normalizing = now;
    playerState.refreshGain();
  });
  library.addListener(() => loudness.want(library.songs));
  var pcWasAway = false;
  librarySync.addListener(() {
    queueState.refreshSource(); // the PC answers: its copy, not the stream
    if (librarySync.pcAway != pcWasAway) {
      pcWasAway = librarySync.pcAway;
      queueState.syncPreload(); // the next one, from where it is now
    }
    loudness.syncChanged();
    loudness.want(library.songs); // the PC's files once it knows it's the PC
  });
  playerState.addListener(
    () => AppWindow.instance.nameAfter(
      title: playerState.isPlaying ? playerState.title : null,
      author: playerState.author,
    ),
  );
  String? lastId;
  playerState.addListener(() {
    final id = playerState.id;
    if (id == null || id == lastId) return;
    if (lastId != null) unawaited(AppWindow.instance.songChanged());
    lastId = id;
    loudness.wantId(id);
  });
  // A streamed song's loudness comes a few seconds after it starts (the PC
  // measures it as it arrives): taken then, not after a minute of it.
  loudness.onMeasured = (ids) {
    final id = playerState.id;
    // The next one, waiting in the player (gapless), takes its values.
    if (queueState.peekNext case final next?
        when ids.contains(next.youtubeId)) {
      queueState.syncPreload();
    }
    if (id == null || !ids.contains(id)) return;
    if (playerState.position < const Duration(seconds: 20)) {
      playerState.refreshGain();
    }
    playerState.refreshEnds();
  };
  final lyricsModel = LyricsModel(
    LyricsService(),
    playerState,
    second: downloadService.lyricsOf,
    translator: downloadService.translateLyrics,
    settings: settings,
  );
  // Before the first track opens (the saved session, below).
  await applyPlatformAudioOptions(playerState.player);
  // Developer knobs for CPU measurements (nothing in normal builds).
  await MpvTuning.apply(playerState.player);
  final stream = playerState.player.stream;
  CpuProbe.count('pos', stream.position);
  CpuProbe.count('buf', stream.buffer);
  CpuProbe.count('bitrate', stream.audioBitrate);

  // The decoded audio file is the source of truth for a song's duration:
  // keep the library in sync with what the player actually reports.
  final db = DatabaseService();
  playerState.trackDurations.listen(
    (e) => db.saveDuration(e.trackId, e.duration),
  );

  // Metrics: what plays here, and the lists Home and Search show of it.
  final playLog = PlayLog();
  final listening = ListeningModel(log: playLog, library: library);
  unawaited(listening.load());
  songsFolder?.onMoved = () {
    queueState.refreshSongs(library.find);
    listening.changed();
  };
  PlayTracker(
    player: playerState,
    queue: queueState,
    log: playLog,
    completed: playerState.player.stream.completed,
    onCounted: listening.changed,
  );

  await libraryLoaded; // the queue takes its songs from it
  await queueState.restoreLastSession(find: library.find);
  if (await MpvTuning.autoplay()) {
    playerState.player.play();
    Future.delayed(
      const Duration(seconds: 4),
      () => MpvTuning.report(playerState.player, playerState.title ?? ''),
    );
  }

  unawaited(librarySync.start());
  handoff.start();
  remote.start();
  final newVersion = AppConfig.newVersions
      ? NewVersion(
          settings: settings,
          current: (await PackageInfo.fromPlatform()).version,
        )
      : null;
  newVersion?.start();

  runApp(
    MultiProvider(
      providers: [
        Provider<SettingsService>.value(value: settings),
        Provider<DownloadService>(
          create: (_) => downloadService,
          dispose: (_, s) => s.dispose(),
        ),
        ChangeNotifierProvider(create: (_) => playerState),
        ChangeNotifierProvider(create: (_) => queueState),
        ChangeNotifierProvider.value(value: lyricsModel),
        ChangeNotifierProvider(
          create: (_) => AppNavigator(
            start: FormFactor.isMobile ? AppRoute.home : AppRoute.library,
          ),
        ),
        ChangeNotifierProvider.value(value: library),
        ChangeNotifierProvider.value(value: listening),
        ChangeNotifierProvider<SongsFolder?>.value(value: songsFolder),
        Provider<StreamSongs>.value(value: streamSongs),
        ChangeNotifierProvider.value(value: playback),
        ChangeNotifierProvider.value(value: playlists),
        ChangeNotifierProvider.value(value: librarySync),
        ChangeNotifierProvider<Handoff?>.value(value: handoff),
        ChangeNotifierProvider<RemoteControl?>.value(value: remote),
        ChangeNotifierProvider<NewVersion?>.value(value: newVersion),
        ChangeNotifierProvider(
          create: (c) =>
              CurrentPlace(c.read<AppNavigator>(), c.read<PlaylistsModel>()),
        ),
        ChangeNotifierProvider(
          create: (c) => SearchModel(
            api: c.read<DownloadService>(),
            settings: settings,
            nav: c.read<AppNavigator>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => SongDownloads(
            c.read<DownloadService>(),
            c.read<LibraryModel>(),
            allowed: () => playback.canDownload,
            quality: () => playback.downloadQuality.name,
            copy: librarySync.copyFromPc,
          ),
        ),
        ChangeNotifierProvider(
          create: (c) => DownloadsUpgrade(
            c.read<DownloadService>(),
            c.read<LibraryModel>(),
            allowed: () => playback.canDownload,
            busy: (song) => queueState.current?.youtubeId == song.youtubeId,
            quality: () => playback.downloadQuality.name,
          ),
        ),
        ChangeNotifierProvider(
          lazy: false, // goes on with an unfinished restore
          create: (c) => LibraryBackupModel(
            settings: settings,
            library: c.read<LibraryModel>(),
            playlists: c.read<PlaylistsModel>(),
            downloads: c.read<SongDownloads>(),
            api: c.read<DownloadService>(),
          )..start(),
        ),
      ],
      child: const MyApp(),
    ),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) async {
    if (_audioInitCompleter != null) return;
    _audioInitCompleter = Completer<void>();
    try {
      await _initAudioSystem(
        sharedPlayer: playerState.player,
        queue: queueState,
      );
      if (Platform.isWindows) {
        _smtcBridge = await WindowsSmtcBridge.create(
          playerState.player,
          queueState,
        );
        logI("Windows SMTC bridge created");
      }
      _wireQueueBridge(queueState, playerState, smtcBridge: _smtcBridge);
      _audioInitCompleter!.complete();
      logI("Audio system ready");
    } catch (e, st) {
      _audioInitCompleter!.completeError(e, st);
      logE("Audio system init failed: $e");
    }
  });

  logI("App started");
  CpuProbe.start(); // only with --dart-define=CPU_PROBE=true
}

/// --- Initialization blocks ---

Future<void> _initPlatformAndMediaKit() async {
  // Before media_kit disposes the players a hot restart left behind.
  detachOrphanedMpvPlayers();
  MediaKit.ensureInitialized();
  detachMpvPlayersOnShutdown();
  logI("media_kit initialized");

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await useAppDataFolderForDatabases();
    logI("sqflite_common_ffi initialized (desktop)");
  } else {
    logI("sqflite default initialized (mobile)");
  }
}

Future<void> _initDatabase() async {
  final db = DatabaseService();
  await db.migrateToSingleThumbnailIfNeeded();
  logI("DB migration checked/applied");

  final songs = await db.getAllSongs();
  if (songs.isNotEmpty) {
    final s = songs.first; // ordered by id DESC → most recent
    logI(
      '[DB] Most recent song:\n'
      '  id         = ${s.id}\n'
      '  youtubeId  = ${s.youtubeId}\n'
      '  title      = "${s.title}"\n'
      '  author     = "${s.author}"\n'
      '  filePath   = ${s.filePath}\n'
      '  thumbnail  = ${s.thumbnailUrl}',
    );
  } else {
    logI('[DB] No songs stored yet');
  }
}

/// The songs folder, which the library's paths are relative to (they're made
/// so the first time). Before anything reads the library.
Future<void> _prepareLibraryFiles(SettingsService settings) async {
  if (Platform.isWindows) {
    await SongsFolder.prepare(settings);
  } else {
    LibraryFiles.root = (await StoragePaths.appDownloadsDir()).path;
  }
  try {
    final n = await DatabaseService().makePathsRelative();
    if (n > 0) logI('[DB] $n paths made relative to the songs folder');
  } catch (e) {
    // Whole paths still work; tried again at the next start.
    logW('[DB] making paths relative: $e');
  }
}

Future<DownloadService> _initDownloadService(SettingsService settings) async {
  final s = DownloadService(settings: settings);
  s.init();
  logI("DownloadService initialized");
  return s;
}

Future<void> _initAudioSystem({
  required Player sharedPlayer,
  required QueueStateModel queue,
}) async {
  // Configure audio session for music playback (iOS/Android).
  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());
  logI("AudioSession configured (music)");

  // Calls, other apps and unplugged headphones pause (or lower) playback.
  if (Platform.isAndroid || Platform.isIOS) {
    final player = queue.player;
    AudioFocus(
      isPlaying: () => player.isPlaying,
      play: sharedPlayer.play,
      pause: sharedPlayer.pause,
      duck: player.setDucked,
      requestFocus: () => session.setActive(true),
    ).attach(session, sharedPlayer.stream.playing);
  }

  // Initialize AudioService with a handler that bridges media_kit's Player.
  audioHandler = await AudioService.init(
    builder: () => MediaKitAudioHandler(sharedPlayer, queue),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'app.burbeat.playback',
      androidNotificationChannelName: 'Burbeat Playback',
      androidNotificationIcon: 'drawable/ic_notification',
      androidStopForegroundOnPause: false,
    ),
  );
  logI("AudioService initialized");
}

/// Publishes current MediaItem to system (audio_service + Windows SMTC) when queue changes.
String? _toArtUri(String? path) {
  if (path == null) return null;
  // A song of another device (remote control, shared library) may have
  // only its web cover.
  if (path.startsWith('https://')) return path;
  final uri = Uri.file(path);
  return uri.toString();
}

void _wireQueueBridge(
  QueueStateModel queue,
  PlayerStateModel player, {
  WindowsSmtcBridge? smtcBridge,
}) {
  void publish() {
    final s = queue.current;
    if (s == null) return;

    audioHandler.customAction('setCurrentItem', {
      'id': s.filePath,
      'title': s.title,
      'artist': s.author,
      'artUri': _toArtUri(s.thumbnailUrl),
      'durationMs': s.duration * 1000,
      'extras': {'youtubeId': s.youtubeId},
    });

    smtcBridge?.updateSong(s);
  }

  publish();
  queue.addListener(publish);
  // The decoded length is exact (the stored one may be missing or rounded).
  player.trackDurations.listen(
    (e) => audioHandler.customAction('setDuration', {
      'youtubeId': e.trackId,
      'durationMs': e.duration.inMilliseconds,
    }),
  );
  logI("Queue bridge wired");
}

/// --- App root ---

/// Shows messages that don't belong to one screen (a song that couldn't
/// stream).
final appMessenger = GlobalKey<ScaffoldMessengerState>();

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // The layout follows the platform; only the debug phone preview (F10
    // on desktop) changes it while the app runs.
    return ValueListenableBuilder<bool>(
      valueListenable: FormFactor.changes,
      builder: (context, _, _) {
        final mobile = FormFactor.isMobile;
        final language = AppLanguage.current.value;
        return MaterialApp(
          // Flutter's own texts (copy, paste, the licenses page) too.
          locale: Locale(language.code),
          supportedLocales: [
            for (final l in AppLanguage.values) Locale(l.code),
          ],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          // A new layout starts over (its text sizes differ too).
          key: ValueKey(mobile),
          title: 'Burbeat',
          scaffoldMessengerKey: appMessenger,
          debugShowCheckedModeBanner: false,
          // Dark only, like most music apps: every screen is designed once.
          theme: AppTheme.theme,
          home: mobile
              ? const MobileShell()
              : const DesktopRoot(shell: DesktopShell()),
          // Debug builds: F12 shows the window size, F10 previews the
          // phone layout on desktop.
          builder: (context, child) {
            final app = Platform.isWindows
                ? WindowButtonsOver(child: child!)
                : child!;
            return kDebugMode
                ? DebugPhonePreview(child: DebugWindowSize(child: app))
                : app;
          },
        );
      },
    );
  }
}

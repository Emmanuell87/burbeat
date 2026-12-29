// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/app/navigation/app_navigator.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/core/platform/form_factor.dart';
import 'package:burbeat/core/platform/local_server.dart';
import 'package:burbeat/core/l10n/language.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/backup/data/library_backup.dart';
import 'package:burbeat/features/backup/state/library_backup_model.dart';
import 'package:burbeat/features/backup/widgets/library_backup_section.dart';
import 'package:burbeat/features/downloads/data/download_service.dart';
import 'package:burbeat/features/downloads/state/downloads_upgrade.dart';
import 'package:burbeat/features/library/state/library_model.dart';
import 'package:burbeat/features/settings/settings.screen.dart';
import 'package:burbeat/features/settings/state/playback_settings.dart';
import 'package:burbeat/features/streaming/stream_songs.dart';
import 'package:burbeat/features/updates/state/new_version.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'dart:convert';
import 'dart:io';

/// Answers the health check from [online], counting how often it's asked.
class _FakeDownloads extends Fake implements DownloadService {
  bool online = true;
  int checks = 0;

  @override
  Future<bool> checkHealth() async {
    checks++;
    return online;
  }
}

/// Keeps the server's address in memory.
class _FakeSettings extends Fake implements SettingsService {
  @override
  bool ownServer = false;

  String typed = 'http://localhost:43817';

  @override
  String get apiUrl => serverAddress;

  @override
  String get serverAddress => ownServer ? 'http://127.0.0.1:43817' : typed;

  @override
  String? language;

  @override
  Future<void> setLanguage(String code) async => language = code;

  @override
  Future<void> setApiUrl(String url) async => typed = url;
}

/// A phone's own server, that only notes which one is used.
class _FakeServer extends LocalServer {
  _FakeServer() : super(phone: true);

  final used = <String>[];

  @override
  Future<void> use(String api) async => used.add(api);
}

/// A restore in whatever state the test sets.
class _FakeBackup extends ChangeNotifier implements LibraryBackupModel {
  @override
  bool isRunning = false;
  @override
  bool blocked = false;
  @override
  int left = 0;
  @override
  int total = 0;
  @override
  int get done => total - left;
  @override
  List<BackupSong> failed = [];

  final calls = <String>[];

  @override
  Future<void> retry() async => calls.add('retry');

  @override
  Future<void> discard() async => calls.add('discard');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeDownloads downloads;
  late _FakeSettings settings;
  late _FakeBackup backup;
  late PlaybackSettings prefs;
  late StreamSongs streams;
  late Directory covers;

  /// What the server keeps for streaming, and the requests about it.
  var serverUsed = 0;
  var serverMax = 0;
  late List<String> cacheCalls;

  setUp(() {
    prefs = PlaybackSettings(SettingsService.inMemory());
    covers = Directory.systemTemp.createTempSync('burbeat_settings_covers_');
    serverUsed = 300 << 20;
    serverMax = 1 << 30;
    cacheCalls = [];
    streams = StreamSongs(
      settings: null,
      library: LibraryModel(SettingsService.inMemory()),
      coversDir: () async => covers,
      client: MockClient((r) async {
        if (r.url.path != '/play/cache') return http.Response('', 404);
        cacheCalls.add(r.method);
        if (r.method == 'DELETE') serverUsed = 0;
        final mb = int.tryParse(r.url.queryParameters['max_mb'] ?? '');
        if (mb != null) serverMax = mb << 20;
        return http.Response(
          jsonEncode({
            'used': serverUsed,
            'max': serverMax,
            'min': 256 << 20,
            'top': 20 << 30,
          }),
          200,
        );
      }),
    );
    downloads = _FakeDownloads();
    settings = _FakeSettings();
    backup = _FakeBackup();
    PackageInfo.setMockInitialValues(
      appName: 'Burbeat',
      packageName: 'app.burbeat',
      version: '9.8.7',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  /// Lets the sizes (files, the server) be measured.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> pump(
    WidgetTester tester, {
    double width = 800,
    NewVersion? newVersion,
  }) async {
    // Tall: every group built at once.
    tester.view.physicalSize = Size(width, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<DownloadService>.value(value: downloads),
          Provider<SettingsService>.value(value: settings),
          ChangeNotifierProvider<NewVersion?>.value(value: newVersion),
          ChangeNotifierProvider<LibraryBackupModel>.value(value: backup),
          ChangeNotifierProvider.value(value: prefs),
          ChangeNotifierProvider(
            create: (_) => LibraryModel(SettingsService.inMemory()),
          ),
          Provider.value(value: streams),
          ChangeNotifierProvider(
            create: (c) => DownloadsUpgrade(downloads, c.read<LibraryModel>()),
          ),
          ChangeNotifierProvider(
            create: (_) => AppNavigator(start: AppRoute.settings),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: SettingsScreen()),
        ),
      ),
    );
    await settle(tester);
  }

  /// Opens a category (desktop's column, or the phone's list).
  Future<void> open(WidgetTester tester, String category) async {
    await tester.tap(find.text(category).first);
    await settle(tester);
  }

  /// Back to the list (the page's arrow).
  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
  }

  testWidgets('desktop: a list of categories, each opening its page alone', (
    tester,
  ) async {
    await pump(tester);

    // The list, nothing open (the top bar has the arrows).
    for (final text in [
      'Playback',
      'Media quality',
      'Storage',
      'Server',
      'Library backup',
      'About',
      'Radio after a search · Keep playing',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Radio after a search'), findsNothing);
    expect(find.byTooltip('Back'), findsNothing);

    // A page alone, with its arrow back.
    await open(tester, 'Playback');
    expect(find.text('Radio after a search'), findsOneWidget);
    expect(find.text('Keep playing'), findsOneWidget);
    expect(find.text('Media quality'), findsNothing);
    await back(tester);
    expect(find.text('Radio after a search · Keep playing'), findsOneWidget);

    await open(tester, 'Media quality');
    expect(find.text('Quality changes from the next song.'), findsOneWidget);
    expect(find.text('Streaming quality'), findsOneWidget);
    expect(find.text('On mobile data'), findsNothing); // the phone's
    expect(find.text('Original (~135 kbps)'), findsOneWidget);
    expect(find.text('All your downloads are in High'), findsOneWidget);
    // Downloads have their own choice (the second Low).
    await tester.tap(find.text('Low').last);
    await settle(tester);
    expect(find.text('All your downloads are in Low'), findsOneWidget);
    expect(find.text('~50 kbps'), findsOneWidget);
    await back(tester);

    await open(tester, 'Storage');
    for (final text in [
      'Streaming cache',
      'Songs and album art kept for streaming',
      '300 MB of 1.0 GB',
      'Cache limit',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Stream on mobile data'), findsNothing);
    await back(tester);

    await open(tester, 'Server');
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('localhost:43817'), findsOneWidget);
    await back(tester);

    await open(tester, 'Library backup');
    expect(find.text('Export'), findsOneWidget);
    await back(tester);

    expect(find.text('9.8.7'), findsOneWidget); // About shows it in the list

    await open(tester, 'About');
    await tester.tap(find.text('Licenses'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('Burbeat'), findsWidgets);
    // Whose it is, under what license, and where its source code is.
    expect(find.textContaining('(C) 2025-2026 Emmanuell87'), findsOneWidget);
    expect(find.textContaining('General Public License'), findsOneWidget);
    expect(find.textContaining('com/Emmanuell87/burbeat'), findsOneWidget);
  });

  testWidgets('desktop, wide: the list and the page open side by side, '
      'centered', (tester) async {
    await pump(tester, width: 1400);
    final nav = tester
        .element(find.byType(SettingsScreen))
        .read<AppNavigator>();
    // The first page, until another is picked.
    expect(find.text('Radio after a search'), findsOneWidget);
    expect(find.text('Radio after a search · Keep playing'), findsNothing);
    expect(find.byTooltip('Back'), findsNothing);
    expect(nav.canGoBack, isFalse);
    final groups = [
      for (final g in find.byType(SettingsGroup).evaluate())
        tester.getRect(find.byWidget(g.widget)),
    ];
    expect(groups.first.right, lessThan(groups.last.left));
    expect(groups.first.left, closeTo(1400 - groups.last.right, 1));

    await open(tester, 'Media quality');
    expect(find.text('Streaming quality'), findsOneWidget);
    expect(find.text('Radio after a search'), findsNothing);
    expect(find.text('Playback'), findsOneWidget); // the list stays
    // The same one again isn't another step back.
    await open(tester, 'Media quality');
    nav.back();
    await settle(tester);
    expect(find.text('Radio after a search'), findsOneWidget);
    expect(nav.canGoBack, isFalse);
  });

  testWidgets('desktop: at the narrowest window, a page\'s rows read whole', (
    tester,
  ) async {
    // The content beside the app's sidebar and queue at its minimum.
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester);
    await open(tester, 'Playback');
    final row = tester.getSize(find.text('Radio after a search'));
    expect(row.width, greaterThan(150)); // not a letter per line
    expect(row.height, lessThan(30));
  });

  testWidgets('tapping the server edits it; saving checks again', (
    tester,
  ) async {
    downloads.online = false;
    await pump(tester);
    await open(tester, 'Server');
    expect(find.text('Offline'), findsOneWidget);

    downloads.online = true;
    await tester.tap(find.text('Offline'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'http://localhost:9000');
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();

    expect(settings.apiUrl, 'http://localhost:9000');
    expect(find.text('localhost:9000'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(downloads.checks, 2);
  });

  testWidgets('a phone with its own server says how it is, and a tap tries '
      'it again', (tester) async {
    final was = LocalServer.instance;
    addTearDown(() => LocalServer.instance = was);
    final server = LocalServer.instance = _FakeServer();
    settings
      ..ownServer = true
      ..typed = 'http://100.64.0.5:43817'; // the PC's: not what it uses
    FormFactor.togglePreview(); // the phone's layout
    addTearDown(FormFactor.togglePreview);
    downloads.online = false;
    await pump(tester);
    await open(tester, 'Server');
    expect(find.text('This phone'), findsWidgets);
    expect(find.textContaining('100.64.0.5'), findsNothing);
    expect(find.byType(Switch), findsNothing);

    downloads.online = true;
    await tester.tap(find.text('Offline'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing); // nothing to type
    expect(server.used, ['http://127.0.0.1:43817']);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('cancelling the edit keeps the server', (tester) async {
    await pump(tester);
    await open(tester, 'Server');
    await tester.tap(find.text('Connected'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'http://localhost:9000');
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();

    expect(settings.apiUrl, 'http://localhost:43817');
    expect(find.text('localhost:43817'), findsOneWidget);
    expect(downloads.checks, 1);
  });

  testWidgets('a restore going on shows how far it is, and stops', (
    tester,
  ) async {
    backup
      ..isRunning = true
      ..total = 54
      ..left = 42;
    await pump(tester);
    await open(tester, 'Library backup');
    expect(find.text('12 of 54'), findsOneWidget);

    await tester.tap(find.text('12 of 54'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();
    expect(backup.calls, isEmpty);

    await tester.tap(find.text('12 of 54'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Stop'));
    await tester.pumpAndSettle();
    expect(backup.calls, ['discard']);
  });

  testWidgets('the language changes from its row, and back', (tester) async {
    addTearDown(() => AppLanguage.current.value = AppLanguage.english);
    await pump(tester);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Español').last);
    await tester.pumpAndSettle();
    expect(find.text('Idioma'), findsOneWidget);
    expect(find.text('Playback'), findsNothing);
    expect(settings.language, 'es');

    await tester.tap(find.text('Español'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    expect(find.text('Playback'), findsWidgets);
  });

  testWidgets('a paused restore can be tried again', (tester) async {
    backup
      ..total = 54
      ..left = 1;
    await pump(tester);
    await open(tester, 'Library backup');
    expect(find.text('Restore paused'), findsOneWidget);

    await tester.tap(find.text('Restore paused'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(backup.calls, ['retry']);
  });

  testWidgets('a finished restore lists what it could not bring back', (
    tester,
  ) async {
    backup.failed = const [
      BackupSong(id: 'lclabc123', title: 'My demo', author: 'Me'),
    ];
    await pump(tester);
    await open(tester, 'Library backup');
    await tester.tap(find.text("1 song couldn't be restored"));
    await tester.pumpAndSettle();
    expect(find.textContaining('My demo'), findsOneWidget);
    expect(find.text('Try again'), findsNothing); // it came from a file

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(backup.calls, ['discard']);
  });

  test('exported files are named down to the second', () {
    expect(
      backupFileName(DateTime(2026, 12, 4, 9, 5, 7)),
      'burbeat-2026-12-04_090507.json',
    );
    expect(
      backupFileName(DateTime(2026, 12, 4, 9, 5, 8)),
      isNot(backupFileName(DateTime(2026, 12, 4, 9, 5, 7))),
    );
  });

  testWidgets('importing says first what it will do', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: const ImportBackupDialog((
          songs: 66,
          alreadyHere: 12,
          toDownload: 53,
          fromFiles: 1,
          playlists: 4,
          merging: ['Rock', 'Study'],
          restoredInto: 'Restored · 14 Dec',
        )),
      ),
    );
    expect(find.text('66 songs and 4 playlists'), findsOneWidget);
    expect(find.text('12 already in your library'), findsOneWidget);
    expect(find.text('53 to download'), findsOneWidget);
    expect(find.textContaining('1 added from files'), findsOneWidget);
    expect(
      find.text(
        'You already have playlists called "Rock" and "Study": the songs '
        "they're missing will be added to them",
      ),
      findsOneWidget,
    );
    expect(find.textContaining('"Restored · 14 Dec"'), findsOneWidget);
  });

  for (final (name, width, phone) in [
    ('phone', 360.0, true),
    ('desktop', 800.0, false),
    ('desktop, wide', 1200.0, false),
  ]) {
    testWidgets('a newer version heads the list, its notice closed or not '
        '($name)', (tester) async {
      if (phone) {
        FormFactor.togglePreview();
        addTearDown(FormFactor.togglePreview);
      }
      final version = NewVersion(
        settings: SettingsService.inMemory({'version.latest': '1.1.0'}),
        current: '1.0.0',
      );
      await version.dismiss();
      expect(version.notice, isNull);
      await pump(tester, width: width, newVersion: version);
      final row = find.text('Burbeat 1.1.0 is out');
      expect(row, findsOneWidget);
      expect(find.text('Download'), findsOneWidget);
      expect(
        tester.getRect(row).top,
        lessThan(tester.getRect(find.text('Media quality').first).top - 60),
      );
    });
  }

  testWidgets('phone: a list of categories, each opening its page', (
    tester,
  ) async {
    FormFactor.togglePreview();
    addTearDown(FormFactor.togglePreview);
    await pump(tester);

    expect(find.byTooltip('Back'), findsOneWidget);
    for (final text in [
      'Radio after a search · Keep playing',
      'Streaming quality · Downloads',
      'Data saving and storage',
      'Mobile data · Streaming cache · History',
      'localhost:43817',
      '9.8.7',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }

    await open(tester, 'Media quality');
    expect(find.text('On Wi‑Fi'), findsOneWidget);
    expect(find.text('On mobile data'), findsOneWidget);
    expect(find.text('Radio after a search'), findsNothing);

    // The arrow goes back to the list.
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(find.text('Streaming quality · Downloads'), findsOneWidget);

    // A page is a step in the history: the back gesture (the shell goes
    // back in it) returns to the list, not out of Settings.
    await open(tester, 'Playback');
    final nav = tester
        .element(find.byType(SettingsScreen))
        .read<AppNavigator>();
    expect(nav.current.route, AppRoute.settings);
    expect(nav.current.settingsPage, 'playback');
    nav.back();
    await settle(tester);
    expect(nav.current.route, AppRoute.settings);
    expect(nav.current.settingsPage, isNull);
    expect(find.text('Streaming quality · Downloads'), findsOneWidget);

    await open(tester, 'Data saving and storage');
    for (final text in [
      'Stream on mobile data',
      'Download on mobile data',
      'Album art on mobile data',
      'Album art of streamed songs',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Cache limit'), findsNothing); // the computer's
  });

  testWidgets('switches and choices change the settings', (tester) async {
    FormFactor.togglePreview();
    addTearDown(FormFactor.togglePreview);
    await pump(tester);

    await open(tester, 'Playback');
    expect(prefs.keepPlaying, isTrue); // on by default
    await tester.tap(find.text('Keep playing'));
    await tester.tap(find.text('Radio after a search'));
    await tester.pump();
    expect(prefs.keepPlaying, isFalse);
    expect(prefs.radioAfterSearch, isFalse);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);

    await open(tester, 'Media quality');
    // Low · Normal · High, lowest first.
    final labels = tester
        .widgetList<Text>(find.textContaining(RegExp(r'^(Low|Normal|High)$')))
        .map((t) => t.data)
        .take(3);
    expect(labels, ['Low', 'Normal', 'High']);
    expect(prefs.streamQualityMobile, StreamQuality.normal);
    await tester.tap(find.text('Low').at(1));
    await tester.pump();
    expect(prefs.streamQualityMobile, StreamQuality.low);
    expect(prefs.streamQualityWifi, StreamQuality.high);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);

    await open(tester, 'Data saving and storage');
    expect(prefs.downloadOnMobile, isTrue);
    await tester.tap(find.text('Small'));
    await tester.tap(find.text('Download on mobile data'));
    await tester.pump();
    expect(prefs.smallArtOnMobile, isTrue);
    expect(prefs.downloadOnMobile, isFalse);
  });

  testWidgets('the streaming cache clears album art and the server\'s songs', (
    tester,
  ) async {
    File('${covers.path}/abcdefghijk.hq.jpg').writeAsBytesSync([1, 2, 3]);
    await pump(tester);
    await open(tester, 'Storage');
    // The cache's, over the listening history's.
    await tester.tap(find.text('Clear').first);
    await settle(tester);
    expect(cacheCalls, ['GET', 'DELETE']);
    expect(find.text('0 KB of 1.0 GB'), findsOneWidget);
    expect(covers.listSync(), isEmpty);
  });

  testWidgets('the cache limit is sent when let go', (tester) async {
    await pump(tester);
    await open(tester, 'Storage');
    // 1 GB is the 3rd of 7 stops; to the far right: 20 GB.
    await tester.drag(find.byType(Slider), const Offset(800, 0));
    await settle(tester);
    expect(cacheCalls, ['GET', 'PUT']);
    expect(serverMax, 20 << 30);
    expect(find.text('20.0 GB'), findsOneWidget);
  });
}

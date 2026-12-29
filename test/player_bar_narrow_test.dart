// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/platform/app_window.dart';
import 'package:burbeat/core/theme/app_theme.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/player/state/artwork_panel.model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/player/widgets/controls/player_controls.widget.dart';
import 'package:burbeat/features/queue/state/queue_panel.model.dart';
import 'package:burbeat/features/queue/state/queue_state.model.dart';
import 'package:burbeat/features/remote/state/remote_control.dart';
import 'package:burbeat/features/sync/state/library_sync.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:provider/provider.dart';

class _Player extends ChangeNotifier implements PlayerStateModel {
  @override
  String? get id => 'one';
  @override
  bool get isMinimized => true;
  @override
  bool get isPlaying => true;
  @override
  bool get isLoading => false;
  @override
  String? get backgroundUrl => null;
  @override
  String? get title => 'A song with quite a long name to show';
  @override
  String? get author => 'Its artist';
  @override
  Duration get duration => const Duration(minutes: 4);
  @override
  Duration get position => const Duration(minutes: 1);
  @override
  double get volume => 0.4;
  @override
  bool sleepAtTrackEnd = false;
  @override
  Duration? sleepRemaining;
  @override
  void setSleepTimer(Duration d) {
    sleepRemaining = d;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Queue extends ChangeNotifier implements QueueStateModel {
  @override
  bool get shuffleEnabled => false;
  @override
  RepeatMode get repeatMode => RepeatMode.off;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Remote extends ChangeNotifier implements RemoteControl {
  @override
  RemoteDevice? get target => null;
  @override
  bool get isControlling => false;
  @override
  bool get isBusy => false;
  @override
  Future<List<RemoteDevice>> devices() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends ChangeNotifier implements LibrarySync {
  @override
  bool get isOn => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Player player;
  setUpAll(() => AppWindow.isSupported = true);
  tearDownAll(() => AppWindow.isSupported = false);

  Future<void> pump(WidgetTester t, double width) async {
    t.view.physicalSize = Size(width, 560);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    player = _Player();
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerStateModel>.value(value: player),
          ChangeNotifierProvider<QueueStateModel>(create: (_) => _Queue()),
          ChangeNotifierProvider<RemoteControl?>(create: (_) => _Remote()),
          ChangeNotifierProvider<LibrarySync?>(create: (_) => _Sync()),
          ChangeNotifierProvider(create: (_) => ArtworkPanelModel()),
          ChangeNotifierProvider(create: (_) => QueuePanelModel()),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.theme.copyWith(
            platform: TargetPlatform.windows,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                height: width < 900 ? 80 : 88, // as the shell gives it
                child: const PlayerControls(showViewToggle: true),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  final more = find.byIcon(LucideIcons.ellipsis);
  final folded = [
    LucideIcons.timer,
    LucideIcons.monitorSmartphone,
    LucideIcons300.pictureInPicture2,
    LucideIcons300.circleDot,
  ];

  const transport = [
    LucideIcons.shuffle,
    Icons.skip_previous,
    Icons.pause,
    Icons.skip_next,
    LucideIcons.repeat,
  ];

  for (final width in [
    AppWindow.minimumContentSize.width,
    800.0,
    899.0,
    900.0,
    1300.0,
  ]) {
    testWidgets('the five controls in one row, whole, at $width px', (t) async {
      await pump(t, width);
      expect(t.takeException(), isNull);
      final icons = [for (final i in transport) t.getRect(find.byIcon(i))];
      for (final (i, r) in icons.indexed) {
        expect(r.center.dy, closeTo(icons.first.center.dy, 1));
        if (i > 0) expect(r.left, greaterThan(icons[i - 1].right));
      }
      expect(
        icons.last.right,
        lessThan(t.getRect(find.byIcon(LucideIcons300.micVocal)).left),
      );
      final row = find.descendant(
        of: find.byType(FittedBox),
        matching: find.byType(Row),
      );
      expect(
        t.getRect(row).width,
        closeTo(t.getSize(row).width, 0.1),
        reason: 'made smaller for lack of room',
      );
      final bar = t.getRect(find.byType(PlayerControls));
      expect(icons[2].center.dx, closeTo(bar.center.dx, 1));
      for (final slider in find.byType(Slider).evaluate()) {
        final r = t.getRect(find.byWidget(slider.widget));
        expect(r.bottom, lessThanOrEqualTo(bar.bottom));
        expect(r.width, greaterThanOrEqualTo(60));
      }
      final narrow = width < 900;
      expect(more, narrow ? findsOneWidget : findsNothing);
      for (final i in folded) {
        expect(find.byIcon(i), narrow ? findsNothing : findsOneWidget);
      }
    });
  }

  testWidgets('narrow, the rest is under one button', (t) async {
    await pump(t, 720);
    await t.tap(more);
    await t.pumpAndSettle();
    for (final i in folded) {
      expect(find.byIcon(i), findsOneWidget);
    }

    // The devices open their own list, and it closes.
    await t.tap(find.text('Play on'));
    await t.pumpAndSettle();
    expect(find.textContaining('Burbeat'), findsWidgets);
    await t.tapAt(const Offset(20, 20));
    await t.pumpAndSettle();
    expect(find.textContaining('Burbeat'), findsNothing);

    // So does the timer; once on, the button is lit and says so.
    Color? lit() => t.widget<Icon>(more).color;
    final off = lit();
    await t.tap(more);
    await t.pumpAndSettle();
    await t.tap(find.text('Sleep timer'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('15'));
    await t.pumpAndSettle();
    expect(player.sleepRemaining, const Duration(minutes: 15));
    expect(lit(), isNot(off));
  });
}

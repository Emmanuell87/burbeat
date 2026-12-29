// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:burbeat/core/l10n/language.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/downloads/widgets/keep_button.dart';
import 'package:burbeat/features/playlists/widgets/playlist_dialogs.dart';
import 'package:burbeat/shells/mobile/player/mobile_player_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/phone_shell.dart';

/// The phone's player, with a song heard by streaming: its ♡ keeps it, and
/// putting it in a playlist doesn't download it. The shell's
/// server gives nothing: a download would fail.
void main() {
  late PhoneShell shell;
  setUpAll(() async => shell = await PhoneShell.create());

  Song heard(String id) =>
      Song.stream(youtubeId: id, title: 'Heard', author: 'Band', duration: 200);

  Future<void> open(WidgetTester tester, Song song) async {
    shell.queue.current = song;
    addTearDown(() => shell.queue.current = null);
    await shell.show(tester, size: PhoneShell.portrait, playerOpen: true);
  }

  /// What waits for the disk goes on.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the ♡ keeps it without its file', (tester) async {
    await open(tester, heard('heardheard1'));
    expect(find.byTooltip('Add to playlist'), findsNothing);
    await tester.tap(find.byTooltip('Add to library'));
    await settle(tester);
    expect(shell.library.find('heardheard1')!.isStream, isTrue);
    // Then, it offers to download it.
    await tester.pump(KeepButton.rest);
    expect(find.byType(KeepButton), findsOneWidget);
    expect(find.byTooltip('Add to library'), findsNothing);
  });

  testWidgets('a downloaded one has it full; one deleted, none', (
    tester,
  ) async {
    await open(tester, shell.library.find('song_000001')!);
    expect(find.byTooltip(tr.downloaded), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await open(
      tester,
      Song(
        youtubeId: 'gone_gone_1',
        title: 'Gone',
        author: 'Band',
        filePath: 'x',
      ),
    );
    expect(find.byType(KeepButton), findsNothing);
  });

  testWidgets('to a playlist: the list at once, kept only if one is picked', (
    tester,
  ) async {
    await open(tester, heard('heardheard2'));
    Future<void> list() async {
      unawaited(
        showAddToPlaylistDialog(
          tester.element(find.byType(MobilePlayerPage)),
          heard('heardheard2'),
        ),
      );
      await settle(tester);
      expect(find.text('Rock'), findsOneWidget);
      expect(shell.library.has('heardheard2'), isFalse);
    }

    await list();
    await tester.tapAt(const Offset(5, 5)); // closed without picking
    await settle(tester);
    expect(shell.library.has('heardheard2'), isFalse);

    await list();
    await tester.tap(find.text('Rock'));
    await settle(tester);
    expect(find.text('Added to "Rock"'), findsOneWidget);
    expect(shell.library.find('heardheard2')!.isStream, isTrue);
    final rock = shell.playlists.playlists.firstWhere((p) => p.name == 'Rock');
    expect(rock.songCount, 1);
  });
}

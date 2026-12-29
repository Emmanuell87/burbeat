// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/ui/message_bar.dart';
import '../../library/widgets/song_actions.dart';
import '../../search/models/search_result.dart';
import '../state/song_downloads.dart';

/// Downloads the song at [link] into the library and tells the user how
/// it went. [song], the search result it came from, names it in the
/// downloads list.
///
/// [context] must outlive the download (a screen's, not a list row's).
Future<void> downloadWithMessage(
  BuildContext context,
  String link, {
  SearchResult? song,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = await context.read<SongDownloads>().download(
    link,
    title: song?.title,
    author: song?.author,
    artUrl: song?.thumbnailUrl,
  );
  if (!context.mounted) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(messageBar(message));
}

/// Lets the user pick an audio file, confirm its title and artist, and
/// imports it into the library, telling them how it went.
///
/// [context] must outlive the import (a screen's, not a list row's).
Future<void> importFileWithMessage(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = await context.read<SongDownloads>().importFile((
    suggestedTitle,
  ) async {
    if (!context.mounted) return null;
    return showSongMetaDialog(context, suggestedTitle: suggestedTitle);
  });
  if (message == null || !context.mounted) return;
  messenger.showSnackBar(SnackBar(content: Text(message)));
}

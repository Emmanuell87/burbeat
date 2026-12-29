// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/network/youtube_refusal.dart';
import '../../../core/utils/logging.dart';
import '../../library/state/library_model.dart';
import '../data/download_service.dart';
import 'song_downloads.dart';

/// "Update existing downloads" (Settings), and a song's own "Update
/// download": saves downloads again in the download quality Settings
/// chooses (up or down; m4a ones saved before go to Opus), one by one, and
/// points each song at its new file. The song playing waits for the next
/// run (its file is open); so does everything while downloads aren't
/// allowed (mobile data, with downloads off there).
class DownloadsUpgrade extends ChangeNotifier {
  DownloadsUpgrade(
    this._service,
    this._library, {
    bool Function()? allowed,
    bool Function(Song song)? busy,
    String Function()? quality,
  }) : _allowed = allowed,
       _busy = busy,
       _quality = quality;

  final DownloadService _service;
  final LibraryModel _library;
  final bool Function()? _allowed;

  /// Whether [Song]'s file is in use (the song playing).
  final bool Function(Song song)? _busy;

  /// The download quality chosen: "high", "normal" or "low".
  final String Function()? _quality;

  /// About what each quality takes per second, in bytes (its kbps / 8).
  static const bytesPerSecond = {
    'high': 135000 ~/ 8,
    'normal': 68000 ~/ 8,
    'low': 51000 ~/ 8,
  };

  bool _running = false;
  int _total = 0;
  int _done = 0;
  DownloadCancel? _cancel;

  /// Songs being updated one at a time from their menu.
  final _single = <String>{};

  /// Songs YouTube has no Opus for, or that failed, in this run.
  int skipped = 0;

  /// Why the last run stopped early (null: it didn't).
  String? stoppedBecause;

  String get quality => _quality?.call() ?? 'high';

  /// "High", "Normal" or "Low" for a quality's name.
  static String labelOf(String quality) => switch (quality) {
    'high' => tr.high,
    'normal' => tr.normal,
    'low' => tr.low,
    _ => quality,
  };
  bool get isRunning => _running;
  int get total => _total;
  int get done => _done;

  /// The downloads not in the chosen quality.
  List<Song> get pending => _library.downloadsNotIn(quality);

  /// How many to update.
  int get left => pending.length;

  /// Whether [song] can be updated: a download not in the chosen quality.
  bool canUpdate(Song song) {
    final q = LibraryModel.downloadQualityOf(song);
    return q != null && q != quality;
  }

  /// About how many bytes updating every pending song frees (positive) or
  /// takes (negative), from their durations and files.
  Future<int> estimateSaving() async {
    final perSecond = bytesPerSecond[quality]!;
    var saving = 0;
    for (final s in pending) {
      if (s.duration <= 0) continue;
      try {
        saving += await File(s.filePath).length() - s.duration * perSecond;
      } catch (_) {}
    }
    return saving;
  }

  /// Updates every pending download, one at a time, until done or [stop].
  Future<void> start() async {
    if (_running) return;
    final songs = pending;
    if (songs.isEmpty) return;
    _running = true;
    _total = songs.length;
    _done = 0;
    skipped = 0;
    stoppedBecause = null;
    notifyListeners();
    try {
      for (final song in songs) {
        if (!_running) break;
        if (!(_allowed?.call() ?? true)) {
          stoppedBecause = SongDownloads.mobileDataOffMessage;
          break;
        }
        if ((_busy?.call(song) ?? false) || _single.contains(song.youtubeId)) {
          skipped++;
        } else if (await _upgrade(song) != null) {
          skipped++;
        }
        _done++;
        notifyListeners();
      }
    } finally {
      _running = false;
      _cancel = null;
      notifyListeners();
    }
  }

  /// Updates one song (its menu); the message to show.
  Future<String> updateOne(Song song) async {
    if (!canUpdate(song)) return tr.alreadyThatQuality;
    if (!(_allowed?.call() ?? true)) return SongDownloads.mobileDataOffMessage;
    if (_busy?.call(song) ?? false) {
      return tr.playingUpdateLater;
    }
    if (_running || !_single.add(song.youtubeId)) {
      return tr.alreadyUpdating;
    }
    notifyListeners();
    try {
      return await _upgrade(song, cancel: DownloadCancel()) ??
          tr.songUpdated(song.title);
    } finally {
      _single.remove(song.youtubeId);
      notifyListeners();
    }
  }

  /// Whether [song] is being updated from its menu.
  bool isUpdating(Song song) => _single.contains(song.youtubeId);

  /// Null when it's done; otherwise why not.
  Future<String?> _upgrade(Song song, {DownloadCancel? cancel}) async {
    final c = cancel ?? (_cancel = DownloadCancel());
    try {
      final fresh = await _service.download(
        SongDownloads.linkFor(song.youtubeId),
        cancel: c,
        replacing: true,
        quality: quality,
      );
      await _library.replaceFile(song.youtubeId, fresh.filePath);
      return null;
    } on DownloadCancelledException {
      return tr.cancelled;
    } on NoBetterAudioException {
      return tr.noOtherQuality;
    } on YoutubeRefusedException catch (e) {
      if (e.why.stopsAll && _running) {
        // The rest would fail the same way: it stops here.
        stoppedBecause = e.why.message();
        _running = false;
      }
      return e.why.message(song.title);
    } catch (e) {
      logW('[Upgrade] ${song.youtubeId} failed: $e');
      return tr.couldntUpdate;
    }
  }

  /// Stops after cancelling the song downloading.
  void stop() {
    _running = false;
    _cancel?.cancel();
    notifyListeners();
  }
}

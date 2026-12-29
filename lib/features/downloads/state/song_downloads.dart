// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/network/youtube_refusal.dart';
import '../../../core/utils/logging.dart';
import '../../library/state/library_model.dart';
import '../data/download_service.dart';
import '../data/storage_paths.dart';
import '../data/util.dart';

/// Title and artist the user confirms for an imported file; null cancels.
typedef AskImportMeta =
    Future<({String title, String author})?> Function(String suggestedTitle);

enum DownloadStatus { queued, downloading }

/// What a download is, as the downloads list shows it. The title and art
/// are known when it comes from a search; a pasted link has only its id.
typedef DownloadItem = ({
  String videoId,
  String? title,
  String? author,
  String? artUrl,
  DownloadStatus status,
  double progress,
});

/// A song waiting in the queue or downloading.
class _Task {
  _Task(
    this.videoId,
    this.link, {
    required this.quiet,
    this.title,
    this.author,
    this.artUrl,
  });

  final String videoId;
  final String link;
  // Known from the start, or looked up as it downloads (a pasted link).
  String? title;
  String? author;
  String? artUrl;

  /// Not asked for by the user (a restore's), so not in [SongDownloads.count].
  bool quiet;
  final cancel = DownloadCancel();
  final done = Completer<String>();
  DownloadStatus status = DownloadStatus.queued;
  double progress = 0;
}

/// Adding songs to the library: downloading YouTube links (queued, one at a
/// time) or importing an audio file. Each returns the message to show the
/// user.
///
/// Shared by every shell. Each song's status ([statusOf], [progressOf])
/// lets its row show it's queued or downloading, and [cancel] takes it out.
class SongDownloads extends ChangeNotifier {
  SongDownloads(
    this._service,
    this._library, {
    bool Function()? allowed,
    String Function()? quality,
    Future<bool> Function(Song song)? copy,
  }) : _allowed = allowed,
       _quality = quality,
       _copy = copy;

  /// Gets the file of a song of the library from the PC, if it's there (no
  /// YouTube).
  final Future<bool> Function(Song song)? _copy;

  /// The quality new downloads are saved in (Settings): "high" by default.
  final String Function()? _quality;

  final DownloadService _service;
  final LibraryModel _library;

  /// Whether the user's downloads may start now (Settings: only on Wi‑Fi).
  final bool Function()? _allowed;

  /// Whether the user's downloads may start now.
  bool get allowed => _allowed?.call() ?? true;

  /// What a download asked for on mobile data says, with downloads off
  /// there in Settings.
  static String get mobileDataOffMessage => tr.mobileDownloadsOff;

  /// Why YouTube gives no song at all now (a block, no internet), as the
  /// last download found; null if it gave it, or refused only that one.
  YoutubeRefusal? get stopped => _stopped;
  YoutubeRefusal? _stopped;

  /// In order: the first one downloads, the rest wait.
  final _tasks = LinkedHashMap<String, _Task>();
  bool _running = false;

  /// The link to download a search result.
  static String linkFor(String youtubeId) =>
      'https://music.youtube.com/watch?v=$youtubeId';

  /// Whether a song is queued or downloading (null: neither).
  DownloadStatus? statusOf(String videoId) => _tasks[videoId]?.status;

  /// 0–1 while it downloads.
  double progressOf(String videoId) => _tasks[videoId]?.progress ?? 0;

  /// Whether a song's last download couldn't be done (cancelled isn't).
  bool failed(String videoId) => _failed.contains(videoId);
  final _failed = <String>{};

  /// Whether anything is queued or downloading.
  bool get isBusy => _tasks.isNotEmpty;

  /// How many songs the user asked for are queued or downloading (a
  /// restore's aren't counted: it shows its own progress).
  int get count => _tasks.values.where((t) => !t.quiet).length;

  /// The songs the user asked for, downloading first, then the waiting ones.
  List<DownloadItem> get items => [
    for (final t in _tasks.values)
      if (!t.quiet)
        (
          videoId: t.videoId,
          title: t.title,
          author: t.author,
          artUrl: t.artUrl,
          status: t.status,
          progress: t.progress,
        ),
  ];

  /// Queues the song at [link]. Completes when it's done (or failed, or was
  /// cancelled) with the message to show. A song already downloaded, or
  /// already queued, isn't queued again; one kept in the library without its
  /// file gets it. [quiet] ones aren't [count]ed, nor get a missing file.
  Future<String> download(
    String link, {
    bool quiet = false,
    String? title,
    String? author,
    String? artUrl,
  }) {
    final videoId = youtubeVideoId(link);
    if (videoId == null) {
      return Future.value(tr.onlySingleSongs);
    }
    final have = _library.find(videoId);
    if (have != null && (quiet || !have.isStream)) {
      return Future.value(tr.alreadyInLibrary);
    }
    if (!quiet && !(_allowed?.call() ?? true)) {
      return Future.value(mobileDataOffMessage);
    }
    final existing = _tasks[videoId];
    if (existing != null) {
      if (!quiet && existing.quiet) {
        // Now the user asked for it too.
        existing.quiet = false;
        notifyListeners();
      }
      return existing.done.future;
    }

    final task = _Task(
      videoId,
      link,
      quiet: quiet,
      title: title,
      author: author,
      artUrl: artUrl,
    );
    _tasks[videoId] = task;
    _failed.remove(videoId);
    notifyListeners();
    if (title == null) unawaited(_nameIt(task));
    _next();
    return task.done.future;
  }

  /// A song downloaded from a pasted link: its title, artist and cover
  /// for the downloads list, looked up meanwhile (no word: it stays
  /// "Song from a link").
  Future<void> _nameIt(_Task task) async {
    try {
      final song = await _service.songOfLink(task.videoId);
      if (song == null || task.title != null) return;
      task
        ..title = song.title
        ..author = song.author
        ..artUrl = song.thumbnailUrl;
      if (_tasks[task.videoId] == task) notifyListeners();
    } catch (e) {
      logW('[Downloads] naming ${task.videoId}: $e');
    }
  }

  /// Takes the song out of the queue, or stops its download.
  void cancel(String videoId) {
    final task = _tasks[videoId];
    if (task == null) return;
    if (task.status == DownloadStatus.queued) {
      _tasks.remove(videoId);
      task.done.complete(tr.downloadCancelled);
      notifyListeners();
    } else {
      task.cancel.cancel(); // its run ends with "cancelled"
    }
  }

  /// Starts the next queued song, if none is downloading.
  Future<void> _next() async {
    if (_running || _tasks.isEmpty) return;
    _running = true;
    final task = _tasks.values.first;
    task.status = DownloadStatus.downloading;
    notifyListeners();

    String message;
    var failed = false;
    try {
      final kept = _library.find(task.videoId);
      if (kept != null && !kept.isStream) {
        // Its file came while it waited.
        throw DuplicateSongException(task.videoId);
      }
      if (kept != null && (await _copy?.call(kept) ?? false)) {
        task.progress = 1;
      } else {
        await _fetch(task, replacing: kept != null);
      }
      _stopped = null;
      message = tr.downloadCompleted;
    } on DuplicateSongException catch (_) {
      message = tr.alreadyInLibrary;
    } on UnsupportedLinkException catch (_) {
      message = tr.onlySingleSongs;
    } on DownloadCancelledException catch (_) {
      message = tr.downloadCancelled;
    } on NoBetterAudioException catch (_) {
      failed = true;
      message = tr.noUsableFormat;
    } on NotPairedException catch (_) {
      failed = true;
      message = tr.notPaired;
    } on SongsFolderMissingException catch (e) {
      failed = true;
      message = tr.songsFolderMissing(e.path);
    } on YoutubeRefusedException catch (e) {
      failed = true;
      message = e.why.message(task.title);
      _stopped = e.why.stopsAll ? e.why : null;
      if (e.why.stopsAll) {
        // The ones waiting would fail the same way, and asking YouTube for
        // each makes a block last longer.
        for (final other in _tasks.values.skip(1).toList()) {
          _tasks.remove(other.videoId);
          _failed.add(other.videoId);
          other.done.complete(message);
        }
      }
    } catch (e) {
      logW('[Downloads] ${task.videoId} failed: $e');
      failed = true;
      message = tr.couldntDownload;
    }
    _tasks.remove(task.videoId);
    if (failed) _failed.add(task.videoId);
    _running = false;
    task.done.complete(message);
    notifyListeners();
    unawaited(_next());
  }

  /// Downloads [task]'s song into the library. [replacing]: it's there, only
  /// its file is missing.
  Future<void> _fetch(_Task task, {required bool replacing}) async {
    final song = await _service.download(
      task.link,
      quality: _quality?.call() ?? 'high',
      replacing: replacing,
      cancel: task.cancel,
      onProgress: (p) {
        // Redraw only on visible steps (every 1%).
        if ((p - task.progress).abs() < 0.01 && p < 1) return;
        task.progress = p;
        notifyListeners();
      },
    );
    if (replacing) {
      await _library.replaceFile(task.videoId, song.filePath);
    } else {
      _library.add(song);
    }
  }

  /// Lets the user pick an audio file, confirm its title and artist with
  /// [askMeta], and copies it into the library. Null if they cancelled.
  Future<String?> importFile(AskImportMeta askMeta) async {
    try {
      final picked = await _service.pickLocalFile();
      if (picked == null) return null;
      final meta = await askMeta(picked.suggestedTitle);
      if (meta == null) return null;
      final song = await _service.saveLocalFile(
        picked.srcPath,
        meta.title,
        meta.author,
      );
      _library.add(song);
      return tr.imported(song.title);
    } on DuplicateSongException catch (_) {
      return tr.fileAlreadyInLibrary;
    } catch (e) {
      logW('[Import] failed: $e');
      return tr.couldntImport;
    }
  }
}

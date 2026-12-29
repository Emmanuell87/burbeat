// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import '../../core/network/youtube_refusal.dart';
import '../../core/utils/logging.dart';
import '../player/state/player_state.model.dart';
import '../queue/state/queue_state.model.dart';
import '../sync/state/library_sync.dart';

/// Gets a song that was asked to play and gives no sound going again, for as
/// long as it's silent: leaving home, the PC goes away with the Wi‑Fi, and a
/// moment later the phone may have no network that works at all.
///
/// - From the PC, which isn't answering: from where it can be heard now, or
///   the next one if it's nowhere else.
/// - From the PC, which answers but the song doesn't come: a phone with its
///   own server gets it from there after [pcPatience].
/// - That server had no internet: tried again a few times.
class SongRescue {
  SongRescue({
    required PlayerStateModel player,
    required QueueStateModel queue,
    required LibrarySync sync,
    required bool Function() ownServer,
    required Future<({bool serverOn, YoutubeRefusal? why})> Function(String id)
    whyNot,
    required this.onGivenUp,
    this.pcPatience = const Duration(seconds: 8),
    this.retryAfter = const Duration(seconds: 3),
  }) : _player = player,
       _queue = queue,
       _sync = sync,
       _ownServer = ownServer,
       _whyNot = whyNot {
    // A phone that can go on without the PC finds out soon whether it's
    // there: the PC has the file ready, so it sounds at once or it's away.
    player.slowStartFor = (file) =>
        ownServer() && _fromPc(file) ? const Duration(seconds: 1) : null;
    player.onSlowStart = (id, waited) => unawaited(_silent(id, waited));
    _failures = player.streamFailures.listen((f) => _failed(f.id, f.title));
  }

  /// Times a song is tried again when the phone's server had no internet.
  static const tries = 5;

  final PlayerStateModel _player;
  final QueueStateModel _queue;
  final LibrarySync _sync;
  final bool Function() _ownServer;
  final Future<({bool serverOn, YoutubeRefusal? why})> Function(String id)
  _whyNot;

  /// The song can't be played, and why.
  final void Function(String? title, bool serverOn, YoutubeRefusal? why)
  onGivenUp;

  /// How long the PC, answering, may take to send a song.
  final Duration pcPatience;

  /// Between tries without internet.
  final Duration retryAfter;

  late final StreamSubscription<Object?> _failures;
  bool _asking = false;
  String? _trying;
  int _tried = 0;

  void dispose() => unawaited(_failures.cancel());

  bool _fromPc(String? file) =>
      file != null &&
      file.startsWith('http') &&
      _sync.isFromPc(Uri.parse(file));

  bool _stillSilent(String id) => _player.id == id && _player.waitingForSound;

  Future<void> _silent(String id, Duration waited) async {
    if (_asking || _sync.role != SyncRole.paired) return;
    if (!_fromPc(_player.currentFile)) return;
    _asking = true;
    try {
      final answers = await _sync.checkPc();
      if (!_stillSilent(id) || !_fromPc(_player.currentFile)) return;
      if (answers && (!_ownServer() || waited < pcPatience)) return;
      _withoutPc(id, answers: answers);
    } finally {
      _asking = false;
    }
  }

  /// False: it's only on the PC, which answers. Nothing else to try.
  bool _withoutPc(String id, {required bool answers}) {
    final song = _queue.current;
    if (song == null || song.youtubeId != id) return true;
    if (answers && song.isLocalImport) return false;
    logW(
      '[Rescue] "${song.title}": the PC '
      '${answers ? "answers, but not with it" : "isn't answering"}',
    );
    _sync.leavePcFor(id);
    _queue.outOfReach?.call(song) ?? false
        ? _queue.skipOutOfReach(id)
        : _queue.openAgain(id, play: _player.isPlaying);
    return true;
  }

  Future<void> _failed(String id, String? title) async {
    final file = _player.currentFile;
    bool moved() => _player.id != id || _player.currentFile != file;
    // The PC went away before the song came: on without it.
    if (_ownServer() && _fromPc(file)) {
      final answers = await _sync.checkPc();
      if (moved() || _withoutPc(id, answers: answers)) return;
    }
    final (:serverOn, :why) = await _whyNot(id);
    if (moved()) return;
    if (_ownServer() && (!serverOn || why == YoutubeRefusal.offline)) {
      if (_trying != id) _tried = 0;
      _trying = id;
      if (_tried < tries) {
        _tried++;
        logW('[Rescue] "$title": no internet, again ($_tried of $tries)');
        await Future<void>.delayed(retryAfter);
        // Not if it was paused meanwhile.
        if (!moved() && _player.isPlaying) _queue.openAgain(id);
        return;
      }
    }
    _trying = null;
    onGivenUp(title, serverOn, why);
  }
}

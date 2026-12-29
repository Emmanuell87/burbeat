// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:burbeat/core/utils/logging.dart';
import 'package:flutter/foundation.dart';
import 'package:burbeat/core/models/song.dart';
import 'package:burbeat/features/player/models/repeat_mode.dart';
import 'package:burbeat/features/queue/data/queue_service.dart';
import 'package:burbeat/features/queue/data/queue_persist.dart';
import 'package:burbeat/core/database/settings_service.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';
import 'package:burbeat/features/remote/state/remote_target.dart';

/// Where a queue came from: its [kind] ("Playlist", "Library") and [name]
/// ("test", "Songs").
typedef QueueSource = ({String kind, String name});

/// Hint to listeners about what produced the latest change.
/// Reset to [none] after each [notifyListeners] call. [next]: on to a song
/// that was ahead in the queue (the next one, or a later one picked on
/// another device).
enum QueueNavIntent { none, next, previous }

/// UI-facing wrapper around QueueService.
/// - Notifies listeners on every state change.
/// - Loads the current track into the player when it changes; expands the
///   player view only when the user picked the song.
class QueueStateModel extends ChangeNotifier {
  final PlayerStateModel player;
  final QueueService _queueService = QueueService();

  QueueStateModel(this.player, {this.settings});

  /// Where the session is saved; null = not saved (tests).
  final SettingsService? settings;

  /// Where the player reads a song from. The app sets it so streamed songs
  /// ([Song.isStream]) play from the server; by default, the song's file.
  String Function(Song song) mediaFor = _fileOf;

  static String _fileOf(Song song) => song.filePath;

  /// Told the song that would play next whenever it changes (the app has
  /// streamed ones fetched ahead, so they start at once).
  void Function(Song next)? onUpcoming;

  String? _announcedNext;

  /// Whether [song] can't play now: it needs the PC (it's only there, or
  /// streams through it) and the PC isn't answering. The app sets it on a
  /// paired device.
  bool Function(Song song)? outOfReach;

  /// Told when a song out of reach was picked and not opened, or was
  /// [skipped] on the way to the next one.
  void Function(Song song, {required bool skipped})? onOutOfReach;

  bool _blocked(Song s) => outOfReach?.call(s) ?? false;

  // ----- Remote control -----

  /// The device this one controls (the same as the player's), or null when
  /// it plays here. Then picks, skips and modes are sent there, and the
  /// queue shows that device's ([mirror]).
  RemoteTarget? get remote => player.remote;

  bool _remoteShuffle = false;
  String? _mirrored;

  /// The queue as a drag, a removal or a tap here left it, while the other
  /// device hasn't said so yet: what it says before that (older) waits, up
  /// to [editWindow], so the rows don't jump back and forth.
  String? _edited;
  DateTime _editedUntil = DateTime(0);
  Timer? _editedTimer;
  void Function()? _heldMirror;
  static const editWindow = Duration(seconds: 3);

  /// Whether another song was picked here and the device controlled still
  /// says it plays [id]: its word is older than the tap.
  bool isAheadOf(String id) => _edited != null && current?.youtubeId != id;

  /// The part of a queue that shows: the song playing and what follows.
  /// (One from Up Next goes in the list there, but not here.)
  static String _shownKey(
    Iterable<Song> playingOn,
    List<Song> upNext,
    RepeatMode? repeat,
    bool shuffle,
    QueueSource? from,
  ) => _mirrorKey(playingOn, 0, upNext, repeat, shuffle, from);

  static String _mirrorKey(
    Iterable<Song> songs,
    int index,
    List<Song> upNext,
    RepeatMode? repeat,
    bool shuffle,
    QueueSource? from,
  ) => [
    for (final s in songs) s.youtubeId,
    '|$index|',
    for (final s in upNext) s.youtubeId,
    '|${repeat?.name}|$shuffle|${from?.name}',
  ].join(',');

  /// A drag, a removal or a tap here, sent to the device this one controls.
  void _editedHere() {
    _mirrored = _mirrorKey(
      _queueService.baseActive,
      _queueService.baseIndex,
      _queueService.upNext,
      _queueService.repeatMode,
      _remoteShuffle,
      _playingFrom,
    );
    _edited = _shownKey(
      [
        ?_queueService.current,
        ..._queueService.baseActive.skip(_queueService.baseIndex + 1),
      ],
      _queueService.upNext,
      _queueService.repeatMode,
      _remoteShuffle,
      _playingFrom,
    );
    _editedUntil = DateTime.now().add(editWindow);
    _editedTimer?.cancel();
    _editedTimer = Timer(editWindow, () {
      _edited = null;
      final held = _heldMirror;
      _heldMirror = null;
      held?.call();
    });
  }

  /// Shows the queue of the device this one controls: [songs] in the order
  /// they play there, at [index], then its Up Next. Nothing opens here.
  void mirror({
    required List<Song> songs,
    required int index,
    List<Song> upNext = const [],
    RepeatMode? repeat,
    bool shuffle = false,
    QueueSource? from,
  }) {
    repeat ??= repeatMode;
    final key = _mirrorKey(songs, index, upNext, repeat, shuffle, from);
    if (_edited != null) {
      final shown = _shownKey(songs.skip(index), upNext, repeat, shuffle, from);
      if (shown == _edited) {
        // It says what was done here: nothing to wait for.
        _edited = null;
        _heldMirror = null;
        _editedTimer?.cancel();
      } else if (DateTime.now().isBefore(_editedUntil)) {
        _heldMirror = () => mirror(
          songs: songs,
          index: index,
          upNext: upNext,
          repeat: repeat,
          shuffle: shuffle,
          from: from,
        );
        return;
      }
    }
    if (key == _mirrored) return;
    // The first time it's another queue, not this one moving on.
    final follows = _mirrored != null;
    _mirrored = key;
    _remoteShuffle = shuffle;
    _playingFrom = from;
    final was = current;
    final ahead = {
      ..._queueService.upNext,
      ..._queueService.baseActive.skip(_queueService.baseIndex + 1),
    }.toList();
    _queueService.mirror(songs, index: index, upNext: upNext);
    _queueService.setRepeat(repeat);
    // It went on (or back) there: shown as if it had been here.
    final now = current;
    if (follows && !identical(now, was)) {
      final base = _queueService.baseActive, at = _queueService.baseIndex + 1;
      if (ahead.any((s) => identical(s, now))) {
        _lastNavIntent = QueueNavIntent.next;
      } else if (at < base.length && identical(base[at], was)) {
        _lastNavIntent = QueueNavIntent.previous;
      }
    }
    notifyListeners();
    _lastNavIntent = QueueNavIntent.none;
  }

  /// A song tapped in the queue of the device this one controls: here at
  /// once, without waiting for it to say so.
  void _pickedThere() {
    _editedHere();
    if (current case final s?) {
      player.showRemote(
        trackId: s.youtubeId,
        title: s.title,
        author: s.author,
        background: s.thumbnailUrl,
        playing: true,
        position: Duration.zero,
        duration: Duration(seconds: s.duration),
      );
    }
    notifyListeners();
  }

  /// A song of this queue picked on another device: told as a move, so the
  /// queue animates it (a tap in the queue here animates its own).
  void _notifyPicked({required bool tapped}) {
    if (!tapped) _lastNavIntent = QueueNavIntent.next;
    notifyListeners();
    _lastNavIntent = QueueNavIntent.none;
  }

  /// Back to playing here: the next [mirror] starts afresh.
  void stopMirroring() {
    _mirrored = null;
    _edited = null;
    _heldMirror = null;
    _editedTimer?.cancel();
    _remoteShuffle = false;
  }

  /// A song out of reach the user picked: told, not opened. True if so.
  bool _refuse(Song? s) {
    if (s == null || !_blocked(s)) return false;
    onOutOfReach?.call(s, skipped: false);
    return true;
  }

  /// Moving forward onto [cur]: if it's out of reach, on to the next one
  /// that isn't (told once it was skipped, if [tell]). None left: the
  /// last one, paused.
  Song? _skipForward(Song? cur, {required bool reveal, bool tell = true}) {
    var song = cur;
    if (song == null || !_blocked(song)) {
      _openIfPresent(song, reveal: reveal);
      return song;
    }
    if (tell) onOutOfReach?.call(song, skipped: true);
    var tries = _queueService.upNext.length + _queueService.baseActive.length;
    while (song != null && _blocked(song) && tries-- > 0) {
      final ahead = _queueService.peekNext;
      if (ahead == null || identical(ahead, song)) break;
      song = _queueService.next();
    }
    if (song != null) {
      _openIfNeeded(song, reveal: reveal, play: !_blocked(song));
    }
    return song;
  }

  /// How many lists were played: tells one from the same one, played again.
  int get listsPlayed => _listsPlayed;
  int _listsPlayed = 0;

  /// The song [next] would play, without moving.
  Song? get peekNext => _queueService.peekNext;

  /// Last navigation intent — readable by listeners *during* a
  /// [notifyListeners] call (it is reset to [QueueNavIntent.none] right
  /// after the call returns).
  QueueNavIntent _lastNavIntent = QueueNavIntent.none;
  QueueNavIntent get lastNavIntent => _lastNavIntent;

  bool _restoringSession = false;

  QueueSource? _playingFrom;

  /// Where the base queue came from, when the caller said so; the phone's
  /// player shows it ("Playing from Playlist" over its name). Saved with
  /// the session.
  QueueSource? get playingFrom => _playingFrom;

  // ----- Read-only views for the UI -----
  Song? get current => _queueService.current;

  List<Song> get upNext => _queueService.upNext;

  List<Song> get baseOriginal => _queueService.baseOriginal;

  List<Song> get baseActive => _queueService.baseActive;

  int get baseIndex => _queueService.baseIndex;

  bool get shuffleEnabled =>
      remote != null ? _remoteShuffle : _queueService.shuffleEnabled;

  RepeatMode get repeatMode => _queueService.repeatMode;

  bool get isEmpty => _queueService.isEmpty;

  // ----- Helpers -----

  /// [reveal]: expand the player view. True only when the user picked a song;
  /// transport (next/previous, media keys, auto-advance) keeps the view as is.
  void _openIfNeeded(Song s, {required bool reveal, bool play = true}) {
    // Always call openTrack so that duplicate songs (same file) restart from
    // 0:00 instead of continuing at the previous position.
    player.openTrack(
      trackId: s.youtubeId,
      filePath: mediaFor(s),
      background: s.thumbnailUrl,
      title: s.title,
      author: s.author,
      reveal: reveal,
      play: play,
    );
  }

  /// A song left the library: takes it out of the queue. If it was playing,
  /// moves on to the next song, keeping play or pause; at the end of the
  /// queue it goes back to the song before it, paused; with nothing left
  /// the player closes.
  void removeSong(Song song) => removeSongs([song]);

  /// [removeSong] for several at once: if the current one goes, the player
  /// moves on to one that stays.
  void removeSongs(List<Song> songs) {
    if (songs.isEmpty) return;
    bool same(Song s) => songs.any(
      (song) =>
          (song.id != null && s.id == song.id) ||
          (song.id == null && s.youtubeId == song.youtubeId),
    );
    if (remote case final r?) {
      // Another device's queue: there too, and it moves on there.
      songs.forEach(r.remove);
      _queueService.removeWhere(same);
      _editedHere();
      notifyListeners();
      return;
    }
    final wasPlaying = player.isPlaying;
    final r = _queueService.removeWhere(same);
    if (r.currentRemoved) {
      final next = r.current;
      if (next == null) {
        player.close();
      } else {
        _openIfNeeded(next, reveal: false, play: wasPlaying && !r.steppedBack);
      }
    }
    notifyListeners();
  }

  void _openIfPresent(Song? s, {required bool reveal}) {
    if (s != null) _openIfNeeded(s, reveal: reveal);
  }

  // ----- Base queue lifecycle -----

  /// Load/replace the base queue (album/playlist) & select the start index.
  ///
  /// Picking a song from a list opens the player only when nothing was
  /// loaded (no player bar yet); a minimized player stays minimized.
  void setBaseQueue(List<Song> songs, {int startAt = 0, QueueSource? from}) {
    if (remote case final r?) {
      if (songs.isNotEmpty) r.load(songs, index: startAt, from: from);
      return;
    }
    _playingFrom = from;
    if (songs.isNotEmpty &&
        _refuse(songs[startAt.clamp(0, songs.length - 1)])) {
      return;
    }
    _listsPlayed++;
    final playerClosed = player.currentFile == null;
    final cur = _queueService.setBaseQueue(songs, startAt: startAt);
    _openIfPresent(cur, reveal: playerClosed);
    notifyListeners();
  }

  /// Continues what another device played: its queue in the order it
  /// played ([songs], shuffle off here), its Up Next, its repeat mode, and
  /// the song at [index] from [position] ([play] false: paused there).
  Future<void> continueFrom({
    required List<Song> songs,
    required int index,
    required Duration position,
    List<Song> upNext = const [],
    RepeatMode? repeat,
    QueueSource? from,
    bool play = true,
  }) async {
    if (songs.isEmpty) return;
    _listsPlayed++;
    _playingFrom = from;
    if (_queueService.shuffleEnabled) _queueService.setShuffle(false);
    final cur = _queueService.setBaseQueue(
      songs,
      startAt: index.clamp(0, songs.length - 1),
    );
    _queueService.clearUpNext();
    for (final s in upNext) {
      _queueService.enqueueUpNext(s);
    }
    if (repeat != null) _queueService.setRepeat(repeat);
    notifyListeners();
    if (cur == null) return;
    await player.openTrackAt(
      trackId: cur.youtubeId,
      filePath: mediaFor(cur),
      background: cur.thumbnailUrl,
      title: cur.title,
      author: cur.author,
      at: position,
      play: play,
    );
  }

  /// Play [songs] shuffled (a list's "Shuffle" button): turns the player's
  /// shuffle on. Opens the player like [setBaseQueue].
  void playShuffled(List<Song> songs, {QueueSource? from}) {
    if (remote case final r?) {
      if (songs.isNotEmpty) r.load(songs, shuffled: true, from: from);
      return;
    }
    _listsPlayed++;
    _playingFrom = from;
    final playerClosed = player.currentFile == null;
    final cur = _queueService.setBaseQueueShuffled(songs);
    _skipForward(cur, reveal: playerClosed);
    notifyListeners();
  }

  /// Adds [songs] at the end of the base if it still plays [from] (the
  /// user may have picked something else meanwhile). Whether they were. If
  /// it had just ended, it goes on with them. Only this device's queue:
  /// the one controlled adds its own.
  bool appendToBase(List<Song> songs, {required QueueSource? from}) {
    if (remote != null || _playingFrom != from || current == null) return false;
    _queueService.appendToBase(songs);
    notifyListeners();
    if (songs.isNotEmpty && player.justEnded) next(userInitiated: false);
    return true;
  }

  /// Takes the songs with these YouTube [ids] out of the base, but the one
  /// playing; Up Next keeps its own. Only of this device's queue.
  void dropFromBase(Set<String> ids) {
    if (remote != null) return;
    _queueService.removeFromBase((s) => ids.contains(s.youtubeId));
    notifyListeners();
  }

  /// Jump to a specific index in the active base order (a tap in the
  /// queue). Keeps the player view as it is. Not [tapped]: picked on
  /// another device.
  void playAt(int index, {bool tapped = true}) {
    final base = _queueService.baseActive;
    if (remote case final r?) {
      if (index < 0 || index >= base.length) return;
      r.jump(index, base[index].youtubeId);
      _queueService.playAt(index);
      return _pickedThere();
    }
    if (index >= 0 && index < base.length && _refuse(base[index])) return;
    final cur = _queueService.playAt(index);
    _openIfPresent(cur, reveal: false);
    _notifyPicked(tapped: tapped);
  }

  // Play now from Up Next (promote & play immediately). Keeps the player
  // view as it is, like any tap in the queue.
  void playNowFromUpNext(int index, {bool tapped = true}) {
    final upNext = _queueService.upNext;
    if (remote case final r?) {
      if (index < 0 || index >= upNext.length) return;
      r.jumpUpNext(index, upNext[index].youtubeId);
      _queueService.playNowFromUpNextAt(index);
      return _pickedThere();
    }
    if (index >= 0 && index < upNext.length && _refuse(upNext[index])) return;
    final cur = _queueService.playNowFromUpNextAt(index);
    _openIfPresent(cur, reveal: false);
    _notifyPicked(tapped: tapped);
  }

  // Reorder base (affects active base; also canonical if shuffle OFF)
  // Controlling another device: moved there too (its queue as it shows
  // here: the songs in the order they play there, shuffle off here).
  void moveBase(int from, int to) {
    final base = _queueService.baseActive;
    if (remote case final r? when from >= 0 && from < base.length) {
      r.moveInQueue(
        upNext: false,
        from: from,
        to: to,
        id: base[from].youtubeId,
      );
    }
    _queueService.moveBase(from, to);
    if (remote != null) _editedHere();
    notifyListeners();
  }

  // Reorder within the Up Next (user-priority) queue.
  void moveUpNext(int from, int to) {
    final up = _queueService.upNext;
    if (remote case final r? when from >= 0 && from < up.length) {
      r.moveInQueue(upNext: true, from: from, to: to, id: up[from].youtubeId);
    }
    _queueService.moveUpNext(from, to);
    if (remote != null) _editedHere();
    notifyListeners();
  }

  // ----- UpNext (user-priority queue) -----

  void enqueueUpNext(Song s) {
    if (remote case final r?) return r.addUpNext(s);
    _queueService.enqueueUpNext(s);
    notifyListeners();
  }

  /// "Add to queue" from a song menu: appends [s] to the end of Up Next.
  void addToQueue(Song s) => remote != null
      ? remote!.addUpNext(s)
      : _queueFromMenu(s, _queueService.enqueueUpNext);

  /// "Play next" from a song menu: puts [s] at the front of Up Next, right
  /// after the current track.
  void playNext(Song s) => remote != null
      ? remote!.playNext(s)
      : _queueFromMenu(s, _queueService.playNext);

  /// With nothing loaded there is no queue to play from, so the song starts
  /// playing instead — without expanding the player (the user queued it,
  /// they didn't pick it to watch).
  void _queueFromMenu(Song s, void Function(Song) enqueue) {
    if (current == null) {
      final cur = _queueService.setBaseQueue([s]);
      _openIfPresent(cur, reveal: false);
    } else {
      enqueue(s);
    }
    notifyListeners();
  }

  bool removeUpNextAt(int i) {
    final up = _queueService.upNext;
    if (remote case final r? when i >= 0 && i < up.length) {
      r.dropFromQueue(upNext: true, index: i, id: up[i].youtubeId);
    }
    final ok = _queueService.removeUpNextAt(i);
    if (ok && remote != null) _editedHere();
    if (ok) notifyListeners();
    return ok;
  }

  bool removeBaseAt(int index) {
    final base = _queueService.baseActive;
    if (remote case final r? when index >= 0 && index < base.length) {
      r.dropFromQueue(upNext: false, index: index, id: base[index].youtubeId);
    }
    final ok = _queueService.removeBaseAt(index);
    if (ok && remote != null) _editedHere();
    if (ok) notifyListeners();
    return ok;
  }

  void clearUpNext() {
    remote?.clearUpNext();
    _queueService.clearUpNext();
    if (remote != null) _editedHere();
    notifyListeners();
  }

  // ----- Modes -----

  void setShuffle(bool enable) {
    if (remote case final r?) {
      _remoteShuffle = enable;
      notifyListeners();
      return r.setShuffle(enable);
    }
    _queueService.setShuffle(enable);
    notifyListeners();
  }

  void reshuffle() {
    if (remote case final r?) return r.setShuffle(true);
    _queueService.reshuffle();
    notifyListeners();
  }

  void setRepeat(RepeatMode m) {
    _queueService.setRepeat(m); // shown at once; sent if it plays there
    remote?.setRepeat(m);
    notifyListeners();
  }

  // ----- Transport -----

  /// Spacing between processed user transport steps. Rapid taps are NOT
  /// dropped — they're enqueued and applied one per step. MUST stay ≥ the
  /// longest per-row animation so consecutive steps don't overlap:
  ///   - remove exit: removeDuration(~70) + library size-collapse(~300) ≈ 370ms
  ///   - insert:      library size-open(~300) + insertDuration(~80)    ≈ 380ms
  /// Overlapping these confuses the animated list's index bookkeeping and a
  /// consumed row flashes back in.
  static const Duration _kNavStep = Duration(milliseconds: 400);

  /// Pending user-initiated transport steps, applied one per [_kNavStep].
  final List<QueueNavIntent> _navQueue = [];
  Timer? _navTimer;

  /// Advance to the next track honoring UpNext > Base and repeat mode.
  ///
  /// User taps are ENQUEUED (none lost) and paced by [_kNavStep]. Auto-advance
  /// (track completion) passes `userInitiated: false` to apply immediately so
  /// continuous playback never stalls or queues behind user taps.
  Song? next({bool userInitiated = true}) {
    if (remote case final r?) {
      if (userInitiated) r.next();
      return current;
    }
    if (!userInitiated) return _applyNav(QueueNavIntent.next);
    _enqueueNav(QueueNavIntent.next);
    return current;
  }

  /// Go back using the history stack. Enqueued + paced like [next].
  Song? previous() {
    if (remote case final r?) {
      r.previous();
      return current;
    }
    _enqueueNav(QueueNavIntent.previous);
    return current;
  }

  /// Call this when playback naturally completes (e.g., from a player callback).
  Song? handlePlaybackCompleted() {
    return next(userInitiated: false);
  }

  // ----- Nav queue plumbing -----

  void _enqueueNav(QueueNavIntent intent) {
    _navQueue.add(intent);
    if (_navTimer == null) {
      // Apply the first step now (responsive), then pace the rest.
      _processNavQueue();
      _navTimer = Timer.periodic(_kNavStep, (_) => _processNavQueue());
    }
  }

  void _processNavQueue() {
    if (_navQueue.isEmpty) {
      _navTimer?.cancel();
      _navTimer = null;
      return;
    }
    _applyNav(_navQueue.removeAt(0));
  }

  Song? _applyNav(QueueNavIntent intent) {
    _lastNavIntent = intent;
    Song? cur;
    if (intent == QueueNavIntent.next) {
      cur = _skipForward(_queueService.next(), reveal: false);
    } else {
      cur = _queueService.previous();
      // Back onto a song out of reach: there, told, paused.
      if (cur != null && _blocked(cur)) {
        onOutOfReach?.call(cur, skipped: false);
        _openIfNeeded(cur, reveal: false, play: false);
      } else {
        _openIfPresent(cur, reveal: false);
      }
    }
    logI('[QueueState] song cur: $cur');
    notifyListeners();
    _lastNavIntent = QueueNavIntent.none;
    return cur;
  }

  /// See [QueueService.refreshSongs].
  void refreshSongs(Song? Function(String youtubeId) find) {
    _queueService.refreshSongs(find);
    notifyListeners();
  }

  // ----- Persistence -----

  /// Saves current queue state asynchronously (fire-and-forget).
  void _persistAsync() {
    final s = settings;
    if (s == null) return;
    final from = _playingFrom;
    QueuePersist.save(
      s,
      _queueService.snapshot().withSource(kind: from?.kind, name: from?.name),
    );
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    // Another device's queue isn't this one's to keep.
    if (!_restoringSession && remote == null) _persistAsync();
    _announceUpcoming();
    syncPreload();
  }

  /// Gapless: the song after this one waits in the player, so it follows
  /// with no gap. Not with repeat one (the same song again), nor a song out
  /// of reach (skipped on the way), nor while another device plays.
  void syncPreload() {
    final next = remote == null && repeatMode != RepeatMode.one
        ? _queueService.peekNext
        : null;
    final ok = next != null && current != null && !_blocked(next);
    player.preloadNext(ok ? next.youtubeId : null, ok ? mediaFor(next) : null);
  }

  void _announceUpcoming() {
    final next = _queueService.peekNext;
    final key = next == null ? null : '${next.youtubeId}|${next.filePath}';
    if (key == _announcedNext) return;
    _announcedNext = key;
    if (next != null) onUpcoming?.call(next);
  }

  /// Restores the last saved queue state without starting playback. [find]
  /// gives the library's songs, which has to be loaded by then.
  Future<void> restoreLastSession({
    Song? Function(String youtubeId)? find,
  }) async {
    final s = settings;
    if (s == null) return;
    final snap = await QueuePersist.load(s);
    if (snap == null) return;

    _restoringSession = true;
    _queueService.restoreSnapshot(snap, find: find);
    final kind = snap.fromKind, name = snap.fromName;
    _playingFrom = kind != null && name != null
        ? (kind: kind, name: name)
        : null;
    super.notifyListeners();
    _restoringSession = false;

    final current = _queueService.current;
    if (current == null) return;
    if (!current.isStream && !File(current.filePath).existsSync()) {
      logW('[QueuePersist] Last track file missing: ${current.filePath}');
      return;
    }

    await player.restoreTrack(
      filePath: mediaFor(current),
      title: current.title,
      author: current.author,
      trackId: current.youtubeId,
      background: current.thumbnailUrl,
    );
    logI('[QueuePersist] Session restored: "${current.title}"');
  }

  /// The current song gave no sound and the PC isn't answering: on to the
  /// next one that can play (told it was skipped); none, it stays, paused.
  void skipOutOfReach(String trackId) {
    final cur = current;
    if (cur == null || cur.youtubeId != trackId) return;
    onOutOfReach?.call(cur, skipped: true);
    final ahead = _queueService.peekNext;
    if (ahead == null || identical(ahead, cur)) {
      _openIfNeeded(cur, reveal: false, play: false);
      notifyListeners();
      return;
    }
    _lastNavIntent = QueueNavIntent.next;
    _skipForward(_queueService.next(), reveal: false, tell: false);
    notifyListeners();
    _lastNavIntent = QueueNavIntent.none;
  }

  /// The current song gave no sound from the PC, which isn't answering:
  /// again from the start, from where it can be heard now ([mediaFor]);
  /// paused if not [play].
  void openAgain(String trackId, {bool play = true}) {
    final cur = current;
    if (remote != null || cur == null || cur.youtubeId != trackId) return;
    _openIfNeeded(cur, reveal: false, play: play);
    notifyListeners();
  }

  /// The current song from its best source now, if it went to the YouTube
  /// stream and hasn't really started (see [PlayerStateModel.switchSource]):
  /// for when the shared library learns the PC answers.
  void refreshSource() {
    if (remote != null) return;
    final current = _queueService.current;
    if (current == null || player.id != current.youtubeId) return;
    if (!player.onStreamNotStarted) return;
    final best = mediaFor(current);
    if (best.contains('/play/')) return; // still the stream
    unawaited(player.switchSource(current.youtubeId, best));
  }

  @override
  void dispose() {
    _editedTimer?.cancel();
    _navTimer?.cancel();
    _navTimer = null;
    super.dispose();
  }
}

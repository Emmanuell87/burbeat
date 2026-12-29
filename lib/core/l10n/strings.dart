// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

/// Every text of the app, in English. [StringsEs] has them in Spanish: a
/// text missing there doesn't compile. Used through `tr` (language.dart).
class Strings {
  const Strings();

  // ── Everywhere ──────────────────────────────────────────────────────────
  String get cancel => 'Cancel';
  String get save => 'Save';
  String get delete => 'Delete';
  String get remove => 'Remove';
  String get clear => 'Clear';
  String get close => 'Close';
  String get back => 'Back';
  String get done => 'Done';
  String get ok => 'OK';
  String get add => 'Add';
  String get edit => 'Edit';
  String get change => 'Change';
  String get stop => 'Stop';
  String get move => 'Move';
  String get retry => 'Retry';
  String get tryAgain => 'Try again';
  String get gotIt => 'Got it';
  String get moreOptions => 'More options';
  String get noMatches => 'No matches.';
  String get unknown => 'Unknown';
  String get device => 'Device';
  String get couldntReachPc => "Couldn't reach the PC.";
  String songs(int n) => _n(n, 'song', 'songs');
  String playlistCount(int n) => _n(n, 'playlist', 'playlists');
  String results(int n) => _n(n, 'result', 'results');
  String plays(int n) => _n(n, 'play', 'plays');
  String playsShort(String n) => '$n plays';
  String doneOf(int done, int total) => '$done of $total';
  String sizeOf(String size, String total) => '$size of $total';
  List<String> get monthsShort => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  // ── Places ──────────────────────────────────────────────────────────────
  String get home => 'Home';
  String get search => 'Search';
  String get library => 'Library';
  String get playlists => 'Playlists';
  String get playlist => 'Playlist';
  String get album => 'Album';
  String get songsTab => 'Songs';
  String get settings => 'Settings';
  String get goBack => 'Go back';
  String get goForward => 'Go forward';
  String get expand => 'Expand';
  String get collapse => 'Collapse';
  String get importLocalFile => 'Import local file';
  String get importAFile => 'Import a file';
  String get goodMorning => 'Good morning';
  String get goodAfternoon => 'Good afternoon';
  String get goodEvening => 'Good evening';
  String get recentlyAdded => 'Recently added';
  String get recentlyPlayed => 'Recently played';
  String get mostPlayed => 'Most played';
  String get scrollMore => 'More';
  String get noSongsYetDesktop => 'No songs yet — search for some above.';
  String get noSongsYetPhone => 'No songs yet. Find some in Search.';
  String downloadingBadge(String label, int n) => '$label, $n downloading';

  // ── The server's state ──────────────────────────────────────────────────
  String get checking => 'Checking…';
  String get connected => 'Connected';
  String get offline => 'Offline';
  String get checkingApi => 'Checking API…';
  String get apiConnected => 'API connected';
  String get apiOffline => 'API offline';

  // ── Songs and their menus ───────────────────────────────────────────────
  String get play => 'Play';
  String get pause => 'Pause';
  String get previous => 'Previous';
  String get next => 'Next';
  String get playNext => 'Play next';
  String get addToQueue => 'Add to queue';
  String get addToPlaylist => 'Add to playlist';
  String get removeFromPlaylist => 'Remove from playlist';
  String get addToLibrary => 'Add to library';
  String get removeFromLibrary => 'Remove from library';
  String get removeFromLibraryQuestion => 'Remove from library?';
  String get deleteSongQuestion => 'Delete song?';
  String get deleteFromDevice => 'Delete from device';
  String get download => 'Download';
  String get removeDownload => 'Remove download';
  String get editMetadata => 'Edit metadata';
  String get importFile => 'Import file';
  String get importVerb => 'Import';
  String get title => 'Title';
  String get artist => 'Artist';
  String get length => 'Length';
  String get metadataUpdated => 'Metadata updated.';
  String get onlyOnThePc => 'Only on the PC';
  String willPlayNext(String title) => '"$title" will play next';
  String addedToQueue(String title) => 'Added "$title" to queue';
  String addedToLibrary(String title) => 'Added "$title" to your library';
  String couldntAdd(String title) => 'Couldn\'t add "$title".';
  String deleteSharedSong(String title) =>
      'It leaves your library here, on the PC and on your other paired devices, and its file is deleted:\n\n$title';
  String deleteStreamedSong(String title) =>
      'It leaves your library and your playlists:\n\n$title';
  String deleteLocalSong(String title) =>
      'This will remove the audio file and artwork from disk:\n\n$title';
  String get playingRemoveLater =>
      "It's playing: remove it after, or play another song.";
  String get removedStaysInLibrary =>
      'Removed from this device. It stays in your library.';
  String get removedStreams =>
      'Removed from this device. It stays in your library and plays by streaming.';

  // ── Library and playlists ───────────────────────────────────────────────
  String get shuffleAll => 'Shuffle all';
  String get noSongsDownloaded => 'No songs downloaded yet.';
  String get noSongsDownloadedPhone =>
      'No songs downloaded yet. Find some in Search.';
  String get filterCtrlF => 'Filter (Ctrl+F)';
  String get closeFilter => 'Close filter';
  String get filterButton => 'Filter';
  String filterSongsHint(int n) =>
      n == 1 ? 'Filter this song…' : 'Filter these ${songs(n)}…';
  String filterPlaylistsHint(int n) =>
      n == 1 ? 'Filter this playlist…' : 'Filter these ${playlistCount(n)}…';
  String get filterLibrary => 'Filter library';
  String get filterPlaylists => 'Filter playlists';
  String get filterByTitleOrArtist => 'Filter by title or artist';
  String get dateAdded => 'Date added';
  String get dateCreated => 'Date created';
  String get songCount => 'Song count';
  String get name => 'Name';
  String sortedBy(String label, {required bool ascending}) =>
      'Sort: $label, ${ascending ? 'ascending' : 'descending'}';
  String get ascendingFlip => 'Ascending (click to flip)';
  String get descendingFlip => 'Descending (click to flip)';
  String get noPlaylistsYet => 'No playlists yet.';
  String get newPlaylist => 'New playlist';
  String get newPlaylistEllipsis => 'New playlist…';
  String get playlistName => 'Playlist name';
  String get create => 'Create';
  String addedToPlaylist(String name) => 'Added to "$name"';
  String removedFromPlaylist(String name) => 'Removed from "$name"';
  String get deletePlaylist => 'Delete playlist';
  String get deletePlaylistQuestion => 'Delete playlist?';
  String deleteNamed(String name) => 'Delete "$name"?';
  String alsoDeleteSongs(int n) =>
      n == 1 ? 'Also delete its song' : 'Also delete its $n songs';
  String get songsLeaveEverywhere =>
      'They leave your library on every device, and their files are deleted.';
  String get filesDeletedHere => 'Their files are deleted from this device.';
  String othersStay(int n) => n == 1
      ? '1 is in other playlists and stays.'
      : '$n are in other playlists and stay.';
  String get editDetails => 'Edit details';
  String get cover => 'Cover';
  String get chooseImage => 'Choose image';
  String get useSongsCovers => "Use the songs' covers";
  String get changeCover => 'Change cover';
  String get description => 'Description';
  String get addADescription => 'Add a description';
  String get giveItAName => 'Give it a name';
  String get couldntSaveChanges => "Couldn't save the changes.";
  String get noSongsInPlaylist => 'No songs in this playlist.';
  String get noSongsInPlaylistPhone =>
      'No songs in this playlist yet. Add some with +.';
  String get playlistOptions => 'Playlist options';
  String get addSongs => 'Add songs';
  String addTo(String name) => 'Add to $name';
  String get inThisPlaylist => 'In this playlist';

  // ── Search ──────────────────────────────────────────────────────────────
  String get searchHintDesktop => 'Search songs or paste a link…';
  String get searchHintPhone => 'Songs, artists or a link';
  String get searchFailed =>
      "Couldn't search now. Check your connection and the server.";
  String get recentSearches => 'Recent searches';
  String get online => 'Online';
  String seeAllInLibrary(int n) => 'See all $n in your library';
  String get clearHistory => 'Clear history';
  String get removeFromHistory => 'Remove from history';
  String get removeFromRecent => 'Remove from recent searches';
  String get editThisSearch => 'Edit this search';
  String get pressSearch => 'Press search to see this song.';
  String get searchIntro => 'Search for songs, or paste a link.';
  String get noResults => 'No results found.';
  String get moreResults => 'More results';
  String get topResult => 'Top result';
  String get fromTheLink => 'From the link';
  String get inYourLibrary => 'In your library';
  String get downloadAll => 'Download all';
  String downloadMore(int n) => 'Download $n more';

  // ── Downloads ───────────────────────────────────────────────────────────
  String get downloads => 'Downloads';
  String get downloaded => 'Downloaded';
  String get downloading => 'Downloading';
  String get inLibrary => 'In your library';
  String get inLibraryDownloadIt => 'Download (already in your library)';
  String get queuedClickToCancel => 'Queued · click to cancel';
  String get cancelDownload => 'Cancel download';
  String downloadingSongs(int n) => 'Downloading ${songs(n)}';
  String get songFromALink => 'Song from a link';
  String get waiting => 'Waiting';
  String get onlySingleSongs =>
      'Only links to a single song are supported for now (not playlists, albums or channels).';
  String get alreadyInLibrary => 'This song is already in your library.';
  String get fileAlreadyInLibrary => 'This file is already in your library.';
  String get downloadCancelled => 'Download cancelled.';
  String get downloadCompleted => 'Download completed.';
  String get couldntDownload => "Couldn't download it. Is the server on?";
  String imported(String title) => 'Imported "$title".';
  String get couldntImport => "Couldn't import the file.";
  String get mobileDownloadsOff =>
      'Downloads on mobile data are off. Change it in Settings.';
  String get mobileStreamingOff =>
      'Streaming on mobile data is off. Change it in Settings.';
  String downloadingSong(String title) => 'Downloading "$title"…';
  String downloadingFirst(String title) => 'Downloading "$title" first…';
  String get noUsableFormat =>
      "This song only comes in a format the app can't keep here.";
  String allInLibrary(String name) =>
      'All of it is in your library: see “$name”.';
  String downloadingInto(int n, String name) =>
      'Downloading ${songs(n)} into “$name”.';
  String updateTo(String quality) => 'Update to $quality';
  String updatingTo(String title, String quality) =>
      'Updating "$title" to $quality…';
  String get alreadyThatQuality => 'This song is already in that quality.';
  String get playingUpdateLater =>
      "It's playing: update it after, or play another song.";
  String get alreadyUpdating => "It's being updated already.";
  String songUpdated(String title) => '"$title" updated.';
  String get cancelled => 'Cancelled.';
  String get noOtherQuality => 'There is no other quality for this song.';
  String get couldntUpdate => "Couldn't update it. Is the server on?";
  String get notPaired =>
      "This device isn't paired with your PC. Pair it in Settings › Shared library.";

  // ── When YouTube doesn't give a song ────────────────────────────────────
  String get thisSong => 'This song';
  String get youtubeBlocked => "Songs aren't reaching this connection for now.";
  String get why => 'Why?';
  String get youtubeBlockedTitle => 'This connection is on hold';
  String get youtubeBlockedBody =>
      'Sometimes the service the songs come from takes an internet connection for a robot and stops answering it. Nothing is broken in the app, and it usually passes by itself after a while.';
  String get youtubeBlockedMeanwhile => 'Meanwhile:';
  List<String> get youtubeBlockedTips => const [
    'The songs you downloaded keep playing.',
    'If you use a VPN, turn it off and try again.',
    'Wait before trying again: insisting can make it last longer.',
  ];
  String songUnavailable(String song) =>
      "$song isn't available anymore, or not in your country.";
  String songForAdults(String song) =>
      "$song is marked for adults only: the app can't get it.";
  String get youtubeOffline =>
      "The songs' service doesn't answer. Check the internet connection.";
  String youtubeRefused(String song) =>
      "$song couldn't be had. Try again in a moment.";
  String couldntPlayNow(String song) =>
      "$song couldn't be played. Try again in a moment.";
  String couldntPlay(String song) =>
      "$song couldn't be played. Is the server on? Check Settings.";

  // ── Player ──────────────────────────────────────────────────────────────
  String get shuffleOn => 'Shuffle: On';
  String get shuffleOff => 'Shuffle: Off';
  String get shuffle => 'Shuffle';
  String get repeat => 'Repeat';
  String repeatIs(String mode) => 'Repeat: $mode';
  String get repeatOff => 'Off';
  String get repeatOne => 'One';
  String get repeatAll => 'All';
  String get showLyrics => 'Show lyrics';
  String get hideLyrics => 'Hide lyrics';
  String get showArtwork => 'Show artwork';
  String get miniplayer => 'Miniplayer';
  String get bubble => 'Bubble';
  String get showMiniplayer => 'Show miniplayer';
  String get keepItOpen => 'Keep it open';
  String get backToFullWindow => 'Back to the full window';
  String get minimize => 'Minimize';
  String get minimizePlayer => 'Minimize player';
  String get backToPlayer => 'Back to player';
  String get minimizeWindow => 'Minimize';
  String get maximizeWindow => 'Maximize';
  String get restoreWindow => 'Restore';
  String get closeWindow => 'Close';
  String get fullScreen => 'Full screen (F11)';
  String get exitFullScreen => 'Exit full screen (Esc)';
  String get volume => 'Volume';
  String get mute => 'Mute';
  String get unmute => 'Unmute';
  String get loading => 'Loading';
  String get nothingPlaying => 'Nothing playing';
  String get sleepTimer => 'Sleep timer';
  String get timer => 'Timer';
  String sleepTimerIs(String status) => 'Sleep timer: $status';
  String minutes(int n) => _n(n, 'minute', 'minutes');
  String hours(int n) => _n(n, 'hour', 'hours');
  String get endOfTrack => 'End of track';
  String get turnOffTimer => 'Turn off timer';
  String get stopsAtSongEnd => 'Stops at the end of this song';
  String get endOfTrackShort => 'End of track';
  String timeLeft(String time) => '$time left';
  String playingFrom(String kind) => 'Playing from $kind';
  String get radio => 'Radio';

  // ── Lyrics ──────────────────────────────────────────────────────────────
  String get lyrics => 'Lyrics';
  String get lyricsNotAvailable => 'Lyrics not available';
  String get noLyrics => 'No lyrics for this song.';
  String get lookingForLyrics => 'Looking for lyrics…';
  String get lyricsNotSynced => "These lyrics aren't synced";
  String get automaticTranslation => 'Automatic translation';
  String get translate => 'Translate (automatic)';
  String get hideTranslation => 'Hide translation';
  String get lyricsAlreadySpanish => 'These lyrics are already in Spanish';
  String get couldntTranslate => "Couldn't translate the lyrics";

  // ── Queue ───────────────────────────────────────────────────────────────
  String get queue => 'Queue';
  String get showQueue => 'Show queue';
  String get nowPlaying => 'Now playing';
  String get upNext => 'Up Next';
  String get upNextBadge => 'UP NEXT';
  String get addToUpNext => 'Add to Up Next';
  String get removeFromUpNext => 'Remove from Up Next';
  String get removeFromQueue => 'Remove from queue';
  String get nextInQueue => 'Next from: Queue';
  String nextFrom(String name) => 'Next from: $name';
  String get shuffled => 'Shuffled';
  String get originalOrder => 'Original';
  String get dragToReorder => 'Drag to reorder';

  // ── Other devices ───────────────────────────────────────────────────────
  String get playOn => 'Play on';
  String playingOn(String device) => 'Playing on $device';
  String pausedOn(String device) => 'Paused on $device';
  String onDevice(String device) => 'On $device';
  String get openOnOther => 'Open Burbeat on your other device to play there.';
  String get thisPc => 'This PC';
  String get thisPhone => 'This phone';
  String get playingFromHere => 'Playing from here';
  String playingWhat(String song) => 'Playing · $song';
  String pausedWhat(String song) => 'Paused · $song';
  String get ready => 'Ready';
  String get continueHere => 'Continue here';
  String get notNow => 'Not now';
  String continuedOn(String device) => 'Continued on $device. Paused here.';
  String stoppedPlaying(String device) => '$device stopped playing.';
  String get nothingToContinue => 'Nothing to continue.';
  String get couldntContinue => "Couldn't continue it here.";
  String closedPlayingHere(String device) => '$device closed. Playing here.';
  String get couldntBringHere => "Couldn't bring the music here.";
  String isntOpen(String device) => "$device isn't open.";
  String couldntReach(String device) => "Couldn't reach $device.";
  String get songOnlyHere => 'This song is only on this device.';
  String get songsOnlyHere => 'These songs are only on this device.';
  String pcAwaySkipped(String title) =>
      'The PC isn\'t answering. Skipped "$title".';
  String get pcAwayOnlyThere =>
      "The PC isn't answering. This song is only there.";
  String get pcAwayStreaming => "The PC isn't answering. Streaming needs it.";

  // ── Settings ────────────────────────────────────────────────────────────
  String get playback => 'Playback';
  String get playbackAbout => 'Radio after a search · Keep playing';
  String get mediaQuality => 'Media quality';
  String get mediaQualityAbout => 'Streaming quality · Downloads';
  String get dataAndStorage => 'Data saving and storage';
  String get dataAndStorageAbout => 'Mobile data · Streaming cache · History';
  String get storage => 'Storage';
  String get storageAbout => 'Streaming cache · Cache limit · History';
  String get sharedLibrary => 'Shared library';
  String get sharedLibraryAbout => 'Pair your phone and PC';
  String get language => 'Language';
  String get server => 'Server';
  String get libraryBackup => 'Library backup';
  String get libraryBackupAbout => 'Export · Import';
  String get about => 'About';
  String get qualityNextSong => 'Quality changes from the next song.';
  String get streaming => 'Streaming';
  String get mobileData => 'Mobile data';
  String get history => 'History';
  String get version => 'Version';
  String versionOut(String version) => 'Burbeat $version is out';
  String youHaveVersion(String version) => 'You have $version';
  String couldntOpenPage(String page) => "Couldn't open $page";
  String get licenses => 'Licenses';
  String get licensesAbout => 'The software this app is made with';

  /// Under the app's name, on the licenses page.
  String get ownLicense =>
      'Free software under the GNU General Public License, version 3. '
      'It comes with no warranty.';
  String get radioAfterSearch => 'Radio after a search';
  String get radioAfterSearchAbout => 'Similar songs follow the one you pick';
  String get keepPlaying => 'Keep playing';
  String get keepPlayingAbout =>
      'When a list ends, more songs like its own. With repeat on, the list again';
  String get normalizeVolume => 'Normalize volume';
  String normalizedTo(String level) => 'All songs equal, $level';
  String get notNormalized => 'Each song as it came';
  String get off => 'Off';
  String get quiet => 'Quiet';
  String get normalLoudness => 'Normal';
  String get loud => 'Loud';
  String get quieter => 'quieter';
  String get likeMostApps => 'like most apps';
  String get louder => 'louder';
  String get skipSilence => 'Skip silence';
  String get skipSilenceAbout => "The quiet seconds at a song's start and end";
  String get onWifi => 'On Wi‑Fi';
  String get onMobileData => 'On mobile data';
  String get streamingQuality => 'Streaming quality';
  String get low => 'Low';
  String get normal => 'Normal';
  String get high => 'High';
  String get downloadQuality => 'Download quality';
  String originalQuality(String bitrate) => 'Original ($bitrate)';
  String get updateDownloads => 'Update existing downloads';
  String get update => 'Update';
  String updatingOf(int n, int total) => 'Updating $n of $total';
  String allDownloadsIn(String quality) => 'All your downloads are in $quality';
  String songsNotIn(int n, String quality) => '${songs(n)} not in $quality';
  String freesAbout(String size) => 'frees about $size';
  String takesAbout(String size) => 'takes about $size more';
  String couldntBeUpdated(int n) => "$n couldn't be updated";
  String get streamOnMobile => 'Stream on mobile data';
  String get streamOnMobileAbout => 'Off: only downloaded songs play';
  String get downloadOnMobile => 'Download on mobile data';
  String get artOnMobile => 'Album art on mobile data';
  String get smallToSaveData => 'Small, to save data';
  String get fullSize => 'Full size';
  String get fullArt => 'Full';
  String get smallArt => 'Small';
  String get streamingCache => 'Streaming cache';
  String get cacheCovers => 'Album art of streamed songs';
  String get cacheServerOffline => 'Album art (the server is offline)';
  String get cacheSongs => 'Songs and album art kept for streaming';
  String get cacheLimit => 'Cache limit';
  String get cacheLimitAbout => 'The most the server keeps for streaming';
  String get cache => 'Cache';
  String get free => 'Free';
  String get listeningHistory => 'Listening history';
  String get listeningHistoryAbout =>
      'What Recently played and Most played use (this device)';
  String get clearHistoryQuestion => 'Clear listening history?';
  String get clearHistoryAbout =>
      'Recently played and Most played start over. Your library and playlists stay as they are.';
  String get nothingYet => 'Nothing yet';

  // ── The songs folder ────────────────────────────────────────────────────
  String get songsFolder => 'Songs folder';
  String get useMusicFolder => 'Use the Music folder';
  String get chooseAnotherFolder => 'Choose another folder…';
  String get whereToKeepSongs => 'Where to keep your songs';
  String get waitForDownloads =>
      'Wait for the downloads to finish, then try again.';
  String get moveSongsQuestion => 'Move your songs?';
  String moveSongsAbout(String to) =>
      'Your songs and covers will be moved to:\n\n$to\n\nNew downloads will go there too.';
  String get songsMoved => 'Songs moved.';
  String get moving => 'Moving…';
  String get alreadyMoving => 'The songs are already being moved.';
  String get alreadyThere => 'Your songs are already there.';
  String get pickOutside => 'Pick a folder outside the current one.';
  String get currentFolderAway =>
      "The current folder isn't there. Connect its drive first.";
  String get notEnoughSpace => "There isn't enough space there.";
  String get sameNamesThere =>
      'That folder has other files with the same names. Pick another one.';
  String get couldntMoveRetry => "Couldn't move the songs. Try again.";
  String get couldntMoveStay =>
      "Couldn't move the songs there. They're still where they were.";
  String songsFolderMissing(String path) =>
      "Can't find the songs folder ($path). Is its drive connected?";

  // ── Library backup ──────────────────────────────────────────────────────
  String get exportVerb => 'Export';
  String get exportAbout => 'Save your playlists and list of songs to a file';
  String get importAbout =>
      'Bring them back from a file; missing songs are downloaded';
  String get details => 'Details';
  String get restoringSongs => 'Restoring your songs';
  String get restorePaused => 'Restore paused';
  String get restoreFinished => 'Restore finished';
  String leftServerAway(int n) => "${songs(n)} left. The server doesn't answer";
  String leftYoutubeBlocked(int n) =>
      "${songs(n)} left. No songs are arriving for now";
  String couldntBeRestored(int n) => "${songs(n)} couldn't be restored";
  String get stopRestoringQuestion => 'Stop restoring?';
  String get stopRestoringAbout =>
      'The songs already restored stay. To get the rest, import the file again.';
  String get fromAFile => 'added from a file, add it again';
  String get keepGoing => 'Keep going';
  String get dismiss => 'Dismiss';
  String restoringBackup(int done, int total) =>
      'Restoring backup · $done of $total';
  String restoringBackupPaused(int left) =>
      'Restoring backup · paused, ${songs(left)} left';
  String get waitForRestore =>
      'Wait for the restore to finish, or stop it first.';
  String get libraryIsEmpty => 'Your library is empty.';
  String savedBackup(int songCount, int playlists) =>
      'Saved ${songs(songCount)} and ${playlistCount(playlists)}.';
  String get couldntSaveFile => "Couldn't save the file.";
  String get libraryRestored => 'Library restored.';
  String backupHas(int songCount, int playlists) =>
      '${songs(songCount)} and ${playlistCount(playlists)}';
  String alreadyHere(int n) => '$n already in your library';
  String toDownload(int n) => '$n to download';
  String fromFiles(int n) =>
      "$n added from files: they can't be downloaded, you'll have to add them again";
  String mergingOne(String name) =>
      "You already have a playlist called $name: the songs it's missing will be added to it";
  String mergingMany(String names) =>
      "You already have playlists called $names: the songs they're missing will be added to them";
  String restoredInto(String name) =>
      'The songs downloaded also go to a new playlist, "$name"';
  String get importLibraryQuestion => 'Import this library?';
  String get nothingDeleted => 'Nothing you have is deleted.';
  String listOf(List<String> names) => switch (names.length) {
    0 => '',
    1 => names.single,
    <= 3 => '${names.take(names.length - 1).join(', ')} and ${names.last}',
    _ => '${names.take(3).join(', ')} and ${names.length - 3} more',
  };
  String restoredOn(DateTime day) =>
      'Restored · ${day.day} ${monthsShort[day.month - 1]}';
  String get notABackup => "This file isn't a Burbeat backup.";
  String get newerBackup =>
      'This backup is from a newer version of the app. Update it first.';

  // ── Shared library ──────────────────────────────────────────────────────
  String get lookingForPc => 'Looking for the PC…';
  String get cantReachPc => "Can't reach the PC";
  String get serverAddressIn => 'The server address is in Settings › Server.';
  String get syncing => 'Syncing…';
  String get notSyncedYet => 'Not synced yet';
  String synced(String ago) => 'Synced $ago';
  String connectedAnd(String sync) => 'Connected · ${sync.toLowerCase()}';
  String get syncNow => 'Sync now';
  String get sync => 'Sync';
  String get justNow => 'just now';
  String minutesAgo(int n) => '$n min ago';
  String hoursAgo(int n) => '$n h ago';
  String daysAgo(int n) => '$n d ago';
  String get couldntGetCode => "Couldn't get a code. Is the server on?";
  String unpairQuestion(String device) => 'Unpair $device?';
  String get unpairAbout =>
      'It keeps its library as it is, but stops syncing until you pair it again.';
  String get unpair => 'Unpair';
  String get couldntRename => "Couldn't rename it. Is the server on?";
  String get shareWithPhone => 'Share with my phone';
  String get shareWithPhoneAbout =>
      'Your phone comes in from the home network, paired with a code. Burbeat has to be open here.';
  String get couldntShare => "Couldn't turn it on. Is the server on?";
  String get firewallAsks => 'If Windows asks about Python, allow it';
  String get firewallAsksAbout =>
      "It's Burbeat's server. Without that, your phone can't reach this PC.";
  String get firewallBlocks => "Windows isn't letting your phone in";
  String get firewallBlocksAbout =>
      'Press Change settings and tick Python, on private and public networks.';
  String get openIt => 'Open';
  String get pairAPhone => 'Pair a phone';
  String get pairAPhoneAbout =>
      'Shows a code to enter on the phone (Settings › Shared library).';
  String enterOnPhone(String time) => 'Enter it on the phone. $time left.';
  String get showCode => 'Show code';
  String get newCode => 'New code';
  String get connectedNow => 'Connected now';
  String lastSeen(String ago) => 'Last seen $ago';
  String get appVersion => 'App';
  String get connectsThrough => 'Connects through';
  String get pairedOn => 'Paired';
  String get lastSync => 'Last sync';
  String get downloadedThere => 'Downloaded there';
  String get recentCopies => 'Recent copies';
  String get rename => 'Rename';
  String get renameDevice => 'Rename device';
  String get myPhone => 'My phone';
  String get noDevicesPaired => 'No devices paired yet';
  String get pcOutOfReach =>
      "Can't reach it now. Songs only on the PC wait for it.";
  String get computer => 'Computer';
  String get pcLastSync => "PC's last sync";
  String get songsOnPc => 'Songs on the PC';
  String get recentFromPc => 'Recent from the PC';
  String get recentFromPcAbout =>
      "Keeps the last songs heard from the PC, up to 500 MB, to play them when it's off.";
  String get unpairThis => 'Unpair this device';
  String get unpairThisAbout => 'Your library stays here; it stops syncing.';
  String get enterSixDigits => 'Enter the 6 digits the PC shows.';
  String get phone => 'Phone';
  String get pairWithPc => 'Pair with your PC';
  String get pairWithPcAbout =>
      'Your library and playlists, the same here and on the PC; songs on the PC play here without downloading. On the PC: Settings › Shared library › Show code.';
  String get pair => 'Pair';
  String get pairing => 'Pairing…';
  String get wrongCode =>
      "That code isn't right, or it expired. Ask the PC for a new one.";
  String get tooManyTries => 'Too many tries. Wait a moment.';
  String couldntPair(int status) => "Couldn't pair ($status).";
  String syncRefused(int status) => 'The PC refused the sync ($status).';
  String get pairWithPcOwnAbout =>
      'This phone plays music on its own. Paired, your library and playlists are the same here and on the PC, and each can control the other. On the PC, on the same Wi‑Fi: Settings › Shared library, share it and show the code.';
  String get lookingForPcs => 'Looking for your PC…';
  String foundPc(String name) => 'Found: $name';
  String get noPcFound =>
      'No PC found yet. Show the code on it, on the same Wi‑Fi, or type the address it shows.';
  String get pcAddress => "PC's address";
  String get wrongAddress =>
      "That's not an address. The PC shows it with the code.";
  String get pcOutOfReachOwn =>
      "It isn't answering. Meanwhile, its songs come from the internet.";
  String get noTailscale => "Tailscale isn't on here";
  String get noTailscaleAbout =>
      'The phone reaches this PC through it. Turn it on in both.';
  String get couldntReachPcServer => "Couldn't reach the PC. Is the server on?";
  String downloadedOf(int n, int? total) =>
      total == null ? '$n songs' : '$n of $total songs';
  String get none => 'None';
}

/// "1 song", "2 songs".
String _n(int n, String one, String many) => '$n ${n == 1 ? one : many}';

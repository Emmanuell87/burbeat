// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'strings.dart';

/// The app's texts in Spanish.
class StringsEs implements Strings {
  const StringsEs();

  // ── Everywhere ──────────────────────────────────────────────────────────
  @override
  String get cancel => 'Cancelar';
  @override
  String get save => 'Guardar';
  @override
  String get delete => 'Eliminar';
  @override
  String get remove => 'Quitar';
  @override
  String get clear => 'Borrar';
  @override
  String get close => 'Cerrar';
  @override
  String get back => 'Atrás';
  @override
  String get done => 'Listo';
  @override
  String get ok => 'OK';
  @override
  String get add => 'Agregar';
  @override
  String get edit => 'Editar';
  @override
  String get change => 'Cambiar';
  @override
  String get stop => 'Detener';
  @override
  String get move => 'Mover';
  @override
  String get retry => 'Reintentar';
  @override
  String get tryAgain => 'Intentar de nuevo';
  @override
  String get gotIt => 'Entendido';
  @override
  String get moreOptions => 'Más opciones';
  @override
  String get noMatches => 'No hay coincidencias.';
  @override
  String get unknown => 'Desconocido';
  @override
  String get device => 'Dispositivo';
  @override
  String get couldntReachPc => 'No se pudo conectar con el PC.';
  @override
  String songs(int n) => _n(n, 'canción', 'canciones');
  @override
  String playlistCount(int n) => _n(n, 'playlist', 'playlists');
  @override
  String results(int n) => _n(n, 'resultado', 'resultados');
  @override
  String plays(int n) => _n(n, 'reproducción', 'reproducciones');
  @override
  String playsShort(String n) => '$n reproducciones';
  @override
  String doneOf(int done, int total) => '$done de $total';
  @override
  String sizeOf(String size, String total) => '$size de $total';
  @override
  List<String> get monthsShort => const [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  // ── Places ──────────────────────────────────────────────────────────────
  @override
  String get home => 'Inicio';
  @override
  String get search => 'Buscar';
  @override
  String get library => 'Biblioteca';
  @override
  String get playlists => 'Playlists';
  @override
  String get playlist => 'Playlist';
  @override
  String get album => 'Álbum';
  @override
  String get songsTab => 'Canciones';
  @override
  String get settings => 'Ajustes';
  @override
  String get goBack => 'Atrás';
  @override
  String get goForward => 'Adelante';
  @override
  String get expand => 'Expandir';
  @override
  String get collapse => 'Contraer';
  @override
  String get importLocalFile => 'Importar un archivo';
  @override
  String get importAFile => 'Importar un archivo';
  @override
  String get goodMorning => 'Buenos días';
  @override
  String get goodAfternoon => 'Buenas tardes';
  @override
  String get goodEvening => 'Buenas noches';
  @override
  String get recentlyAdded => 'Agregadas recientemente';
  @override
  String get recentlyPlayed => 'Escuchadas recientemente';
  @override
  String get mostPlayed => 'Más escuchadas';
  @override
  String get scrollMore => 'Más';
  @override
  String get noSongsYetDesktop =>
      'Todavía no hay canciones: busca alguna arriba.';
  @override
  String get noSongsYetPhone =>
      'Todavía no hay canciones. Encuentra alguna en Buscar.';
  @override
  String downloadingBadge(String label, int n) => '$label, $n descargando';

  // ── The server's state ──────────────────────────────────────────────────
  @override
  String get checking => 'Comprobando…';
  @override
  String get connected => 'Conectado';
  @override
  String get offline => 'Sin conexión';
  @override
  String get checkingApi => 'Comprobando el servidor…';
  @override
  String get apiConnected => 'Servidor conectado';
  @override
  String get apiOffline => 'Servidor sin conexión';

  // ── Songs and their menus ───────────────────────────────────────────────
  @override
  String get play => 'Reproducir';
  @override
  String get pause => 'Pausar';
  @override
  String get previous => 'Anterior';
  @override
  String get next => 'Siguiente';
  @override
  String get playNext => 'Reproducir a continuación';
  @override
  String get addToQueue => 'Agregar a la cola';
  @override
  String get addToPlaylist => 'Agregar a una playlist';
  @override
  String get removeFromPlaylist => 'Quitar de la playlist';
  @override
  String get addToLibrary => 'Agregar a la biblioteca';
  @override
  String get removeFromLibrary => 'Quitar de la biblioteca';
  @override
  String get removeFromLibraryQuestion => '¿Quitar de la biblioteca?';
  @override
  String get deleteSongQuestion => '¿Eliminar la canción?';
  @override
  String get deleteFromDevice => 'Eliminar del dispositivo';
  @override
  String get download => 'Descargar';
  @override
  String get removeDownload => 'Quitar la descarga';
  @override
  String get editMetadata => 'Editar datos';
  @override
  String get importFile => 'Importar archivo';
  @override
  String get importVerb => 'Importar';
  @override
  String get title => 'Título';
  @override
  String get artist => 'Artista';
  @override
  String get length => 'Duración';
  @override
  String get metadataUpdated => 'Datos actualizados.';
  @override
  String get onlyOnThePc => 'Solo en el PC';
  @override
  String willPlayNext(String title) => '"$title" sonará a continuación';
  @override
  String addedToQueue(String title) => '"$title" se agregó a la cola';
  @override
  String addedToLibrary(String title) => '"$title" se agregó a tu biblioteca';
  @override
  String couldntAdd(String title) => 'No se pudo agregar "$title".';
  @override
  String deleteSharedSong(String title) =>
      'Sale de tu biblioteca aquí, en el PC y en tus otros dispositivos vinculados, y se elimina su archivo:\n\n$title';
  @override
  String deleteStreamedSong(String title) =>
      'Sale de tu biblioteca y de tus playlists:\n\n$title';
  @override
  String deleteLocalSong(String title) =>
      'Se eliminarán el archivo de audio y su portada:\n\n$title';
  @override
  String get playingRemoveLater =>
      'Está sonando: quítala después, o pon otra canción.';
  @override
  String get removedStaysInLibrary =>
      'Se quitó de este dispositivo. Sigue en tu biblioteca.';
  @override
  String get removedStreams =>
      'Se quitó de este dispositivo. Sigue en tu biblioteca y suena por streaming.';

  // ── Library and playlists ───────────────────────────────────────────────
  @override
  String get shuffleAll => 'Aleatorio';
  @override
  String get noSongsDownloaded => 'Todavía no hay canciones descargadas.';
  @override
  String get noSongsDownloadedPhone =>
      'Todavía no hay canciones descargadas. Encuentra alguna en Buscar.';
  @override
  String get filterCtrlF => 'Filtrar (Ctrl+F)';
  @override
  String get closeFilter => 'Cerrar el filtro';
  @override
  String get filterButton => 'Filtrar';
  @override
  String filterSongsHint(int n) =>
      n == 1 ? 'Filtrar esta canción…' : 'Filtrar estas ${songs(n)}…';
  @override
  String filterPlaylistsHint(int n) =>
      n == 1 ? 'Filtrar esta playlist…' : 'Filtrar estas ${playlistCount(n)}…';
  @override
  String get filterLibrary => 'Filtrar la biblioteca';
  @override
  String get filterPlaylists => 'Filtrar las playlists';
  @override
  String get filterByTitleOrArtist => 'Filtrar por título o artista';
  @override
  String get dateAdded => 'Fecha de agregado';
  @override
  String get dateCreated => 'Fecha de creación';
  @override
  String get songCount => 'Cantidad de canciones';
  @override
  String get name => 'Nombre';
  @override
  String sortedBy(String label, {required bool ascending}) =>
      'Orden: $label, ${ascending ? 'ascendente' : 'descendente'}';
  @override
  String get ascendingFlip => 'Ascendente (clic para invertir)';
  @override
  String get descendingFlip => 'Descendente (clic para invertir)';
  @override
  String get noPlaylistsYet => 'Todavía no hay playlists.';
  @override
  String get newPlaylist => 'Nueva playlist';
  @override
  String get newPlaylistEllipsis => 'Nueva playlist…';
  @override
  String get playlistName => 'Nombre de la playlist';
  @override
  String get create => 'Crear';
  @override
  String addedToPlaylist(String name) => 'Agregada a "$name"';
  @override
  String removedFromPlaylist(String name) => 'Se quitó de "$name"';
  @override
  String get deletePlaylist => 'Eliminar playlist';
  @override
  String get deletePlaylistQuestion => '¿Eliminar la playlist?';
  @override
  String deleteNamed(String name) => '¿Eliminar "$name"?';
  @override
  String alsoDeleteSongs(int n) => n == 1
      ? 'Eliminar también su canción'
      : 'Eliminar también sus $n canciones';
  @override
  String get songsLeaveEverywhere =>
      'Salen de tu biblioteca en todos los dispositivos y se eliminan sus archivos.';
  @override
  String get filesDeletedHere =>
      'Sus archivos se eliminan de este dispositivo.';
  @override
  String othersStay(int n) => n == 1
      ? '1 está en otras playlists y se queda.'
      : '$n están en otras playlists y se quedan.';
  @override
  String get editDetails => 'Editar detalles';
  @override
  String get cover => 'Portada';
  @override
  String get chooseImage => 'Elegir imagen';
  @override
  String get useSongsCovers => 'Usar las portadas de las canciones';
  @override
  String get changeCover => 'Cambiar portada';
  @override
  String get description => 'Descripción';
  @override
  String get addADescription => 'Agrega una descripción';
  @override
  String get giveItAName => 'Ponle un nombre';
  @override
  String get couldntSaveChanges => 'No se pudieron guardar los cambios.';
  @override
  String get noSongsInPlaylist => 'Esta playlist no tiene canciones.';
  @override
  String get noSongsInPlaylistPhone =>
      'Esta playlist todavía no tiene canciones. Agrégalas con +.';
  @override
  String get playlistOptions => 'Opciones de la playlist';
  @override
  String get addSongs => 'Agregar canciones';
  @override
  String addTo(String name) => 'Agregar a $name';
  @override
  String get inThisPlaylist => 'Ya está en esta playlist';

  // ── Search ──────────────────────────────────────────────────────────────
  @override
  String get searchHintDesktop => 'Busca canciones o pega un enlace…';
  @override
  String get searchHintPhone => 'Canciones, artistas o un enlace';
  @override
  String get searchFailed =>
      'No se pudo buscar ahora. Revisa tu conexión y el servidor.';
  @override
  String get recentSearches => 'Búsquedas recientes';
  @override
  String get online => 'En línea';
  @override
  String seeAllInLibrary(int n) => 'Ver las $n en tu biblioteca';
  @override
  String get clearHistory => 'Borrar historial';
  @override
  String get removeFromHistory => 'Quitar del historial';
  @override
  String get removeFromRecent => 'Quitar de las búsquedas recientes';
  @override
  String get editThisSearch => 'Editar esta búsqueda';
  @override
  String get pressSearch => 'Toca buscar para ver esta canción.';
  @override
  String get searchIntro => 'Busca canciones, o pega un enlace.';
  @override
  String get noResults => 'No se encontraron resultados.';
  @override
  String get moreResults => 'Más resultados';
  @override
  String get topResult => 'Mejor resultado';
  @override
  String get fromTheLink => 'Del enlace';
  @override
  String get inYourLibrary => 'En tu biblioteca';
  @override
  String get downloadAll => 'Descargar todo';
  @override
  String downloadMore(int n) => 'Descargar $n más';

  // ── Downloads ───────────────────────────────────────────────────────────
  @override
  String get downloads => 'Descargas';
  @override
  String get downloaded => 'Descargada';
  @override
  String get downloading => 'Descargando';
  @override
  String get inLibrary => 'En tu biblioteca';
  @override
  String get inLibraryDownloadIt => 'Descargar (ya está en tu biblioteca)';
  @override
  String get queuedClickToCancel => 'En espera · clic para cancelar';
  @override
  String get cancelDownload => 'Cancelar la descarga';
  @override
  String downloadingSongs(int n) => 'Descargando ${songs(n)}';
  @override
  String get songFromALink => 'Canción de un enlace';
  @override
  String get waiting => 'En espera';
  @override
  String get onlySingleSongs =>
      'Por ahora solo sirven los enlaces de una canción (no de playlists, álbumes ni canales).';
  @override
  String get alreadyInLibrary => 'Esta canción ya está en tu biblioteca.';
  @override
  String get fileAlreadyInLibrary => 'Este archivo ya está en tu biblioteca.';
  @override
  String get downloadCancelled => 'Descarga cancelada.';
  @override
  String get downloadCompleted => 'Descarga completa.';
  @override
  String get couldntDownload =>
      'No se pudo descargar. ¿Está encendido el servidor?';
  @override
  String imported(String title) => 'Se importó "$title".';
  @override
  String get couldntImport => 'No se pudo importar el archivo.';
  @override
  String get mobileDownloadsOff =>
      'Las descargas con datos móviles están desactivadas. Cámbialo en Ajustes.';
  @override
  String get mobileStreamingOff =>
      'El streaming con datos móviles está desactivado. Cámbialo en Ajustes.';
  @override
  String downloadingSong(String title) => 'Descargando "$title"…';
  @override
  String downloadingFirst(String title) => 'Primero se descarga "$title"…';
  @override
  String get noUsableFormat =>
      'Esta canción solo viene en un formato que la app no puede guardar aquí.';
  @override
  String allInLibrary(String name) =>
      'Ya tienes todo en tu biblioteca: mira “$name”.';
  @override
  String downloadingInto(int n, String name) =>
      'Descargando ${songs(n)} en “$name”.';
  @override
  String updateTo(String quality) => 'Pasar a calidad $quality';
  @override
  String updatingTo(String title, String quality) =>
      'Pasando "$title" a calidad $quality…';
  @override
  String get alreadyThatQuality => 'Esta canción ya está en esa calidad.';
  @override
  String get playingUpdateLater =>
      'Está sonando: actualízala después, o pon otra canción.';
  @override
  String get alreadyUpdating => 'Ya se está actualizando.';
  @override
  String songUpdated(String title) => '"$title" se actualizó.';
  @override
  String get cancelled => 'Cancelado.';
  @override
  String get noOtherQuality => 'No hay otra calidad para esta canción.';
  @override
  String get couldntUpdate =>
      'No se pudo actualizar. ¿Está encendido el servidor?';
  @override
  String get notPaired =>
      'Este dispositivo no está vinculado con tu PC. Vincúlalo en Ajustes › Biblioteca compartida.';

  // ── When YouTube doesn't give a song ────────────────────────────────────
  @override
  String get thisSong => 'Esta canción';
  @override
  String get youtubeBlocked =>
      'Por ahora no están llegando canciones a esta conexión.';
  @override
  String get why => '¿Por qué?';
  @override
  String get youtubeBlockedTitle => 'Esta conexión está en pausa';
  @override
  String get youtubeBlockedBody =>
      'A veces el servicio de donde llegan las canciones confunde una conexión de internet con un robot y deja de responderle. La app no está dañada, y casi siempre se quita solo después de un rato.';
  @override
  String get youtubeBlockedMeanwhile => 'Mientras tanto:';
  @override
  List<String> get youtubeBlockedTips => const [
    'Las canciones que descargaste siguen sonando.',
    'Si usas una VPN, apágala e intenta de nuevo.',
    'Espera antes de reintentar: insistir puede hacer que dure más.',
  ];
  @override
  String songUnavailable(String song) =>
      '$song ya no está disponible, o no lo está en tu país.';
  @override
  String songForAdults(String song) =>
      '$song está marcada solo para adultos: la app no puede traerla.';
  @override
  String get youtubeOffline =>
      'El servicio de las canciones no responde. Revisa la conexión a internet.';
  @override
  String youtubeRefused(String song) =>
      '$song no se pudo traer. Intenta de nuevo en un momento.';
  @override
  String couldntPlayNow(String song) =>
      '$song no se pudo reproducir. Intenta de nuevo en un momento.';
  @override
  String couldntPlay(String song) =>
      '$song no se pudo reproducir. ¿Está encendido el servidor? Revisa Ajustes.';

  // ── Player ──────────────────────────────────────────────────────────────
  @override
  String get shuffleOn => 'Aleatorio: activado';
  @override
  String get shuffleOff => 'Aleatorio: desactivado';
  @override
  String get shuffle => 'Aleatorio';
  @override
  String get repeat => 'Repetir';
  @override
  String repeatIs(String mode) => 'Repetir: $mode';
  @override
  String get repeatOff => 'desactivado';
  @override
  String get repeatOne => 'una';
  @override
  String get repeatAll => 'todas';
  @override
  String get showLyrics => 'Mostrar la letra';
  @override
  String get hideLyrics => 'Ocultar la letra';
  @override
  String get showArtwork => 'Mostrar la portada';
  @override
  String get miniplayer => 'Minirreproductor';
  @override
  String get bubble => 'Burbuja';
  @override
  String get showMiniplayer => 'Mostrar el minirreproductor';
  @override
  String get keepItOpen => 'Dejarlo abierto';
  @override
  String get backToFullWindow => 'Volver a la ventana completa';
  @override
  String get minimize => 'Minimizar';
  @override
  String get minimizePlayer => 'Minimizar el reproductor';
  @override
  String get backToPlayer => 'Volver al reproductor';
  @override
  String get minimizeWindow => 'Minimizar';
  @override
  String get maximizeWindow => 'Maximizar';
  @override
  String get restoreWindow => 'Restaurar';
  @override
  String get closeWindow => 'Cerrar';
  @override
  String get fullScreen => 'Pantalla completa (F11)';
  @override
  String get exitFullScreen => 'Salir de pantalla completa (Esc)';
  @override
  String get volume => 'Volumen';
  @override
  String get mute => 'Silenciar';
  @override
  String get unmute => 'Activar el sonido';
  @override
  String get loading => 'Cargando';
  @override
  String get nothingPlaying => 'No suena nada';
  @override
  String get sleepTimer => 'Temporizador';
  @override
  String get timer => 'Temporizador';
  @override
  String sleepTimerIs(String status) => 'Temporizador: $status';
  @override
  String minutes(int n) => _n(n, 'minuto', 'minutos');
  @override
  String hours(int n) => _n(n, 'hora', 'horas');
  @override
  String get endOfTrack => 'Al terminar la canción';
  @override
  String get turnOffTimer => 'Quitar el temporizador';
  @override
  String get stopsAtSongEnd => 'Se detiene al terminar esta canción';
  @override
  String get endOfTrackShort => 'Fin de canción';
  @override
  String timeLeft(String time) => 'Quedan $time';
  @override
  String playingFrom(String kind) => 'Reproduciendo desde: $kind';
  @override
  String get radio => 'Radio';

  // ── Lyrics ──────────────────────────────────────────────────────────────
  @override
  String get lyrics => 'Letra';
  @override
  String get lyricsNotAvailable => 'No hay letra disponible';
  @override
  String get noLyrics => 'Esta canción no tiene letra.';
  @override
  String get lookingForLyrics => 'Buscando la letra…';
  @override
  String get lyricsNotSynced => 'Esta letra no está sincronizada';
  @override
  String get automaticTranslation => 'Traducción automática';
  @override
  String get translate => 'Traducir (automático)';
  @override
  String get hideTranslation => 'Ocultar la traducción';
  @override
  String get lyricsAlreadySpanish => 'Esta letra ya está en español';
  @override
  String get couldntTranslate => 'No se pudo traducir la letra';

  // ── Queue ───────────────────────────────────────────────────────────────
  @override
  String get queue => 'Cola';
  @override
  String get showQueue => 'Mostrar la cola';
  @override
  String get nowPlaying => 'Sonando ahora';
  @override
  String get upNext => 'A continuación';
  @override
  String get upNextBadge => 'A CONTINUACIÓN';
  @override
  String get addToUpNext => 'Agregar a «A continuación»';
  @override
  String get removeFromUpNext => 'Quitar de «A continuación»';
  @override
  String get removeFromQueue => 'Quitar de la cola';
  @override
  String get nextInQueue => 'Siguen en la cola';
  @override
  String nextFrom(String name) => 'Siguen en «$name»';
  @override
  String get shuffled => 'Mezclada';
  @override
  String get originalOrder => 'Original';
  @override
  String get dragToReorder => 'Arrastra para reordenar';

  // ── Other devices ───────────────────────────────────────────────────────
  @override
  String get playOn => 'Reproducir en';
  @override
  String playingOn(String device) => 'Sonando en $device';
  @override
  String pausedOn(String device) => 'En pausa en $device';
  @override
  String onDevice(String device) => 'En $device';
  @override
  String get openOnOther =>
      'Abre Burbeat en tu otro dispositivo para reproducir allá.';
  @override
  String get thisPc => 'Este PC';
  @override
  String get thisPhone => 'Este celular';
  @override
  String get playingFromHere => 'Controlado desde aquí';
  @override
  String playingWhat(String song) => 'Sonando · $song';
  @override
  String pausedWhat(String song) => 'En pausa · $song';
  @override
  String get ready => 'Listo';
  @override
  String get continueHere => 'Continuar aquí';
  @override
  String get notNow => 'Ahora no';
  @override
  String continuedOn(String device) => 'Sigue en $device. Aquí quedó en pausa.';
  @override
  String stoppedPlaying(String device) => '$device dejó de reproducir.';
  @override
  String get nothingToContinue => 'No hay nada que continuar.';
  @override
  String get couldntContinue => 'No se pudo continuar aquí.';
  @override
  String closedPlayingHere(String device) =>
      '$device se cerró. Ahora suena aquí.';
  @override
  String get couldntBringHere => 'No se pudo traer la música aquí.';
  @override
  String isntOpen(String device) => 'Burbeat no está abierta en $device.';
  @override
  String couldntReach(String device) => 'No se pudo conectar con $device.';
  @override
  String get songOnlyHere => 'Esta canción solo está en este dispositivo.';
  @override
  String get songsOnlyHere => 'Estas canciones solo están en este dispositivo.';
  @override
  String pcAwaySkipped(String title) => 'El PC no responde. Se saltó "$title".';
  @override
  String get pcAwayOnlyThere =>
      'El PC no responde. Esta canción solo está allá.';
  @override
  String get pcAwayStreaming => 'El PC no responde. El streaming lo necesita.';

  // ── Settings ────────────────────────────────────────────────────────────
  @override
  String get playback => 'Reproducción';
  @override
  String get playbackAbout => 'Radio tras una búsqueda · Seguir sonando';
  @override
  String get mediaQuality => 'Calidad de audio';
  @override
  String get mediaQualityAbout => 'Calidad del streaming · Descargas';
  @override
  String get dataAndStorage => 'Ahorro de datos y almacenamiento';
  @override
  String get dataAndStorageAbout =>
      'Datos móviles · Caché de streaming · Historial';
  @override
  String get storage => 'Almacenamiento';
  @override
  String get storageAbout =>
      'Caché de streaming · Límite del caché · Historial';
  @override
  String get sharedLibrary => 'Biblioteca compartida';
  @override
  String get sharedLibraryAbout => 'Vincula tu celular y tu PC';
  @override
  String get language => 'Idioma';
  @override
  String get server => 'Servidor';
  @override
  String get libraryBackup => 'Copia de la biblioteca';
  @override
  String get libraryBackupAbout => 'Exportar · Importar';
  @override
  String get about => 'Acerca de';
  @override
  String get qualityNextSong => 'La calidad cambia desde la próxima canción.';
  @override
  String get streaming => 'Streaming';
  @override
  String get mobileData => 'Datos móviles';
  @override
  String get history => 'Historial';
  @override
  String get version => 'Versión';
  @override
  String versionOut(String version) => 'Ya salió Burbeat $version';
  @override
  String youHaveVersion(String version) => 'Tienes la $version';
  @override
  String couldntOpenPage(String page) => 'No se pudo abrir $page';
  @override
  String get licenses => 'Licencias';
  @override
  String get licensesAbout => 'El software con el que está hecha la app';
  @override
  String get ownLicense =>
      'Software libre bajo la Licencia Pública General de GNU, versión 3. '
      'No tiene ninguna garantía.';
  @override
  String get radioAfterSearch => 'Radio tras una búsqueda';
  @override
  String get radioAfterSearchAbout =>
      'Después de la canción que elijas, suenan otras parecidas';
  @override
  String get keepPlaying => 'Seguir sonando';
  @override
  String get keepPlayingAbout =>
      'Al terminar una lista, suenan canciones parecidas. Si repetir está activado, la lista empieza de nuevo';
  @override
  String get normalizeVolume => 'Normalizar el volumen';
  @override
  String normalizedTo(String level) =>
      'Todas las canciones al mismo volumen, $level';
  @override
  String get notNormalized => 'Cada canción con su volumen original';
  @override
  String get off => 'No';
  @override
  String get quiet => 'Bajo';
  @override
  String get normalLoudness => 'Normal';
  @override
  String get loud => 'Alto';
  @override
  String get quieter => 'más bajo';
  @override
  String get likeMostApps => 'como en la mayoría de apps';
  @override
  String get louder => 'más alto';
  @override
  String get skipSilence => 'Saltar silencios';
  @override
  String get skipSilenceAbout =>
      'Quita el silencio al inicio y al final de cada canción';
  @override
  String get onWifi => 'Con Wi‑Fi';
  @override
  String get onMobileData => 'Con datos móviles';
  @override
  String get streamingQuality => 'Calidad del streaming';
  @override
  String get low => 'Baja';
  @override
  String get normal => 'Normal';
  @override
  String get high => 'Alta';
  @override
  String get downloadQuality => 'Calidad de las descargas';
  @override
  String originalQuality(String bitrate) => 'Original ($bitrate)';
  @override
  String get updateDownloads => 'Actualizar las descargas que ya tienes';
  @override
  String get update => 'Actualizar';
  @override
  String updatingOf(int n, int total) => 'Actualizando $n de $total';
  @override
  String allDownloadsIn(String quality) =>
      'Todas tus descargas están en calidad $quality';
  @override
  String songsNotIn(int n, String quality) =>
      '${songs(n)} en otra calidad que $quality';
  @override
  String freesAbout(String size) => 'libera unos $size';
  @override
  String takesAbout(String size) => 'ocupa unos $size más';
  @override
  String couldntBeUpdated(int n) =>
      n == 1 ? '1 no se pudo actualizar' : '$n no se pudieron actualizar';
  @override
  String get streamOnMobile => 'Streaming con datos móviles';
  @override
  String get streamOnMobileAbout => 'Desactivado: solo suenan las descargadas';
  @override
  String get downloadOnMobile => 'Descargar con datos móviles';
  @override
  String get artOnMobile => 'Portadas con datos móviles';
  @override
  String get smallToSaveData => 'Pequeñas, para ahorrar datos';
  @override
  String get fullSize => 'Tamaño completo';
  @override
  String get fullArt => 'Completas';
  @override
  String get smallArt => 'Pequeñas';
  @override
  String get streamingCache => 'Caché de streaming';
  @override
  String get cacheCovers => 'Portadas de las canciones en streaming';
  @override
  String get cacheServerOffline => 'Portadas (el servidor no responde)';
  @override
  String get cacheSongs => 'Canciones y portadas guardadas para el streaming';
  @override
  String get cacheLimit => 'Límite del caché';
  @override
  String get cacheLimitAbout =>
      'Lo máximo que guarda el servidor para el streaming';
  @override
  String get cache => 'Caché';
  @override
  String get free => 'Libre';
  @override
  String get listeningHistory => 'Historial de escucha';
  @override
  String get listeningHistoryAbout =>
      'Con esto se arman «Escuchadas recientemente» y «Más escuchadas» en este dispositivo';
  @override
  String get clearHistoryQuestion => '¿Borrar el historial de escucha?';
  @override
  String get clearHistoryAbout =>
      '«Escuchadas recientemente» y «Más escuchadas» empiezan de cero. Tu biblioteca y tus playlists quedan como están.';
  @override
  String get nothingYet => 'Nada todavía';

  // ── The songs folder ────────────────────────────────────────────────────
  @override
  String get songsFolder => 'Carpeta de canciones';
  @override
  String get useMusicFolder => 'Usar la carpeta de Música';
  @override
  String get chooseAnotherFolder => 'Elegir otra carpeta…';
  @override
  String get whereToKeepSongs => 'Dónde guardar tus canciones';
  @override
  String get waitForDownloads =>
      'Espera a que terminen las descargas e intenta de nuevo.';
  @override
  String get moveSongsQuestion => '¿Mover tus canciones?';
  @override
  String moveSongsAbout(String to) =>
      'Tus canciones y portadas se moverán a:\n\n$to\n\nLas nuevas descargas también irán allá.';
  @override
  String get songsMoved => 'Canciones movidas.';
  @override
  String get moving => 'Moviendo…';
  @override
  String get alreadyMoving => 'Las canciones ya se están moviendo.';
  @override
  String get alreadyThere => 'Tus canciones ya están ahí.';
  @override
  String get pickOutside => 'Elige una carpeta fuera de la actual.';
  @override
  String get currentFolderAway =>
      'La carpeta actual no está. Conecta primero su disco.';
  @override
  String get notEnoughSpace => 'No hay suficiente espacio ahí.';
  @override
  String get sameNamesThere =>
      'Esa carpeta tiene otros archivos con los mismos nombres. Elige otra.';
  @override
  String get couldntMoveRetry =>
      'No se pudieron mover las canciones. Intenta de nuevo.';
  @override
  String get couldntMoveStay =>
      'No se pudieron mover las canciones. Siguen donde estaban.';
  @override
  String songsFolderMissing(String path) =>
      'No se encuentra la carpeta de canciones ($path). ¿Está conectado su disco?';

  // ── Library backup ──────────────────────────────────────────────────────
  @override
  String get exportVerb => 'Exportar';
  @override
  String get exportAbout =>
      'Guarda tus playlists y tu lista de canciones en un archivo';
  @override
  String get importAbout =>
      'Tráelas de vuelta desde un archivo; las canciones que falten se descargan';
  @override
  String get details => 'Detalles';
  @override
  String get restoringSongs => 'Restaurando tus canciones';
  @override
  String get restorePaused => 'Restauración en pausa';
  @override
  String get restoreFinished => 'Restauración terminada';
  @override
  String leftServerAway(int n) => 'Faltan ${songs(n)}. El servidor no responde';
  @override
  String leftYoutubeBlocked(int n) =>
      'Faltan ${songs(n)}. Por ahora no están llegando canciones';
  @override
  String couldntBeRestored(int n) => n == 1
      ? '1 canción no se pudo restaurar'
      : '$n canciones no se pudieron restaurar';
  @override
  String get stopRestoringQuestion => '¿Detener la restauración?';
  @override
  String get stopRestoringAbout =>
      'Las canciones ya restauradas se quedan. Para traer el resto, importa el archivo de nuevo.';
  @override
  String get fromAFile => 'agregada desde un archivo, agrégala de nuevo';
  @override
  String get keepGoing => 'Continuar';
  @override
  String get dismiss => 'Descartar';
  @override
  String restoringBackup(int done, int total) =>
      'Restaurando la copia · $done de $total';
  @override
  String restoringBackupPaused(int left) =>
      'Restaurando la copia · en pausa, faltan ${songs(left)}';
  @override
  String get waitForRestore =>
      'Espera a que termine la restauración, o deténla primero.';
  @override
  String get libraryIsEmpty => 'Tu biblioteca está vacía.';
  @override
  String savedBackup(int songCount, int playlists) =>
      'Se guardaron ${songs(songCount)} y ${playlistCount(playlists)}.';
  @override
  String get couldntSaveFile => 'No se pudo guardar el archivo.';
  @override
  String get libraryRestored => 'Biblioteca restaurada.';
  @override
  String backupHas(int songCount, int playlists) =>
      '${songs(songCount)} y ${playlistCount(playlists)}';
  @override
  String alreadyHere(int n) => '$n ya en tu biblioteca';
  @override
  String toDownload(int n) => '$n por descargar';
  @override
  String fromFiles(int n) => n == 1
      ? '1 agregada desde un archivo: no se puede descargar, tendrás que agregarla de nuevo'
      : '$n agregadas desde archivos: no se pueden descargar, tendrás que agregarlas de nuevo';
  @override
  String mergingOne(String name) =>
      'Ya tienes una playlist llamada $name: se le agregarán las canciones que le faltan';
  @override
  String mergingMany(String names) =>
      'Ya tienes playlists llamadas $names: se les agregarán las canciones que les faltan';
  @override
  String restoredInto(String name) =>
      'Las canciones descargadas también van a una playlist nueva, "$name"';
  @override
  String get importLibraryQuestion => '¿Importar esta biblioteca?';
  @override
  String get nothingDeleted => 'No se elimina nada de lo que tienes.';
  @override
  String listOf(List<String> names) => switch (names.length) {
    0 => '',
    1 => names.single,
    <= 3 => '${names.take(names.length - 1).join(', ')} y ${names.last}',
    _ => '${names.take(3).join(', ')} y ${names.length - 3} más',
  };
  @override
  String restoredOn(DateTime day) =>
      'Restauradas · ${day.day} ${monthsShort[day.month - 1]}';
  @override
  String get notABackup => 'Este archivo no es una copia de Burbeat.';
  @override
  String get newerBackup =>
      'Esta copia es de una versión más nueva de la app. Actualízala primero.';

  // ── Shared library ──────────────────────────────────────────────────────
  @override
  String get lookingForPc => 'Buscando el PC…';
  @override
  String get cantReachPc => 'No se puede conectar con el PC';
  @override
  String get serverAddressIn =>
      'La dirección del servidor está en Ajustes › Servidor.';
  @override
  String get syncing => 'Sincronizando…';
  @override
  String get notSyncedYet => 'Sin sincronizar todavía';
  @override
  String synced(String ago) => 'Sincronizado $ago';
  @override
  String connectedAnd(String sync) => 'Conectado · ${sync.toLowerCase()}';
  @override
  String get syncNow => 'Sincronizar ahora';
  @override
  String get sync => 'Sincronizar';
  @override
  String get justNow => 'ahora mismo';
  @override
  String minutesAgo(int n) => 'hace $n min';
  @override
  String hoursAgo(int n) => 'hace $n h';
  @override
  String daysAgo(int n) => 'hace $n d';
  @override
  String get couldntGetCode =>
      'No se pudo obtener un código. ¿Está encendido el servidor?';
  @override
  String unpairQuestion(String device) => '¿Desvincular $device?';
  @override
  String get unpairAbout =>
      'Conserva su biblioteca como está, pero deja de sincronizar hasta que lo vincules de nuevo.';
  @override
  String get unpair => 'Desvincular';
  @override
  String get couldntRename =>
      'No se pudo cambiar el nombre. ¿Está encendido el servidor?';
  @override
  String get shareWithPhone => 'Compartir con mi celular';
  @override
  String get shareWithPhoneAbout =>
      'Tu celular entra por la red de la casa, vinculado con un código. Burbeat tiene que estar abierto aquí.';
  @override
  String get couldntShare => 'No se pudo activar. ¿Está encendido el servidor?';
  @override
  String get firewallAsks => 'Si Windows pregunta por Python, permítelo';
  @override
  String get firewallAsksAbout =>
      'Es el servidor de Burbeat. Sin eso, tu celular no puede llegar a este PC.';
  @override
  String get firewallBlocks => 'Windows no deja entrar a tu celular';
  @override
  String get firewallBlocksAbout =>
      'Pulsa Cambiar la configuración y marca Python, en redes privadas y públicas.';
  @override
  String get openIt => 'Abrir';
  @override
  String get pairAPhone => 'Vincular un celular';
  @override
  String get pairAPhoneAbout =>
      'Muestra un código para escribir en el celular (Ajustes › Biblioteca compartida).';
  @override
  String enterOnPhone(String time) => 'Escríbelo en el celular. Quedan $time.';
  @override
  String get showCode => 'Mostrar código';
  @override
  String get newCode => 'Código nuevo';
  @override
  String get connectedNow => 'Conectado ahora';
  @override
  String lastSeen(String ago) => 'Visto $ago';
  @override
  String get appVersion => 'App';
  @override
  String get connectsThrough => 'Se conecta por';
  @override
  String get pairedOn => 'Vinculado';
  @override
  String get lastSync => 'Última sincronización';
  @override
  String get downloadedThere => 'Descargadas allá';
  @override
  String get recentCopies => 'Copias recientes';
  @override
  String get rename => 'Cambiar nombre';
  @override
  String get renameDevice => 'Cambiar el nombre';
  @override
  String get myPhone => 'Mi celular';
  @override
  String get noDevicesPaired => 'Todavía no hay dispositivos vinculados';
  @override
  String get pcOutOfReach =>
      'No se puede conectar ahora. Las canciones que solo están en el PC lo esperan.';
  @override
  String get computer => 'Computador';
  @override
  String get pcLastSync => 'Última sincronización del PC';
  @override
  String get songsOnPc => 'Canciones en el PC';
  @override
  String get recentFromPc => 'Recientes del PC';
  @override
  String get recentFromPcAbout =>
      'Guarda las últimas canciones escuchadas del PC, hasta 500 MB, para que suenen cuando esté apagado.';
  @override
  String get unpairThis => 'Desvincular este dispositivo';
  @override
  String get unpairThisAbout =>
      'Tu biblioteca se queda aquí; deja de sincronizarse.';
  @override
  String get enterSixDigits => 'Escribe los 6 números que muestra el PC.';
  @override
  String get phone => 'Celular';
  @override
  String get pairWithPc => 'Vincular con tu PC';
  @override
  String get pairWithPcAbout =>
      'Tu biblioteca y tus playlists, iguales aquí y en el PC; las canciones del PC suenan aquí sin descargarlas. En el PC: Ajustes › Biblioteca compartida › Mostrar código.';
  @override
  String get pair => 'Vincular';
  @override
  String get pairing => 'Vinculando…';
  @override
  String get wrongCode =>
      'Ese código no es correcto o ya venció. Pídele uno nuevo al PC.';
  @override
  String get tooManyTries => 'Demasiados intentos. Espera un momento.';
  @override
  String couldntPair(int status) => 'No se pudo vincular ($status).';
  @override
  String syncRefused(int status) =>
      'El PC rechazó la sincronización ($status).';
  @override
  String get pairWithPcOwnAbout =>
      'Este celular pone la música él solo. Vinculados, tu biblioteca y tus playlists son las mismas aquí y en el PC, y cada uno puede controlar al otro. En el PC, en el mismo Wi‑Fi: Ajustes › Biblioteca compartida, actívala y muestra el código.';
  @override
  String get lookingForPcs => 'Buscando tu PC…';
  @override
  String foundPc(String name) => 'Encontrado: $name';
  @override
  String get noPcFound =>
      'Todavía no aparece el PC. Muestra el código en él, en el mismo Wi‑Fi, o escribe la dirección que muestra.';
  @override
  String get pcAddress => 'Dirección del PC';
  @override
  String get wrongAddress =>
      'Eso no es una dirección. El PC la muestra junto al código.';
  @override
  String get pcOutOfReachOwn =>
      'No responde. Mientras tanto, sus canciones llegan de internet.';
  @override
  String get noTailscale => 'Tailscale no está encendido aquí';
  @override
  String get noTailscaleAbout =>
      'El celular llega a este PC por ahí. Enciéndelo en los dos.';
  @override
  String get couldntReachPcServer =>
      'No se pudo conectar con el PC. ¿Está encendido el servidor?';
  @override
  String downloadedOf(int n, int? total) =>
      total == null ? '$n canciones' : '$n de $total canciones';
  @override
  String get none => 'Ninguna';
}

/// "1 canción", "2 canciones".
String _n(int n, String one, String many) => '$n ${n == 1 ? one : many}';

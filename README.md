# Burbeat

A personal music player for **Windows and Android**, made with Flutter, in
English and Spanish. It keeps your music library in order, plays it on your PC
and your phone, and lets each one pick up where the other left off.

> **Work in progress.** This is a personal project, shared as it is.

## Features

- **Library and playlists:** songs with artwork, sorting and filtering,
  playlists with covers made from their songs, and a backup of it all in one
  file.
- **Player:** queue with "Up next", drag to reorder, shuffle, repeat, gapless
  playback, the same loudness for every song, skipped silences and a sleep
  timer.
- **Lyrics** in time with the song, and a basic translation of them.
- **Import** your own audio files, and search for songs to add.
- **PC and phone together:** the same library on both, control one from the
  other, or continue on this one what was playing on the other.
- **Two layouts:** a desktop one (sidebar, side panels, a mini player and a
  floating bubble) and a phone one (bottom tabs, full-screen player).
- **Background playback** with the system's media controls.
- Your library and what you listened to stay on your devices. No accounts, no
  ads, no tracking.

## How it works

```
 Burbeat (Windows / Android)  --->  Burbeat's server  --->  the internet
   library, player, queue           search, audio, lyrics
```

The app plays; a small server finds things for it. The server is a program of
its own, in [its own repository](https://github.com/Emmanuell87/burbeat-server), and there are two ways to
have it:

- **Inside the app.** It comes in the same installer or APK, starts and closes
  with the app, and only answers to it.
- **On your PC, run by you,** for the PC and for the phones you pair with it.

The app also talks to two others directly: the image servers the artwork comes
from, and [LRCLIB](https://lrclib.net), a free, community-run lyrics database
(it's sent the artist, title and duration of the song that is playing). When
you ask for a translation, the server sends the lyrics to Google Translate.

The server inside the app keeps one part of itself up to date:
[yt-dlp](https://github.com/yt-dlp/yt-dlp). It looks on PyPI twice a day.

The installer and the APK ask GitHub once a day, at most, whether a newer
Burbeat is out, and say so. The question carries nothing about you (GitHub sees
the address it comes from, as any website does), and nothing is downloaded by
itself. A build made from the source doesn't ask.

## Run it

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.44
or newer) and [the server](https://github.com/Emmanuell87/burbeat-server)
running on this PC.

```bash
flutter pub get
flutter run -d windows
```

The app looks for the server at `http://localhost:43817`. To use another
address, add `--dart-define=API_URL=http://<ip>:43817`.

### The PC and the phone together

On the PC, in *Settings > Shared library*, turn on *Share with my phone* and
show a code. On the phone, on the same Wi-Fi, the same page finds the PC and
asks for that code. If Windows asks about Python, allow it: it's the server.

It's off until you turn it on, and only paired phones get in. What goes between
them isn't encrypted, so it's meant for your home network, not a public one.
With [Tailscale](https://tailscale.com/) on both it is, and it works away from
home too.

### On a phone

Without a server of its own, an app takes everything from the PC's. Android, for its part, blocks plain HTTP unless the address
is listed. Put the PC's Tailscale address in `android/local.properties` (not
tracked by git; see `android/local.properties.example`):

```properties
burbeat.apiHosts=100.64.0.5
```

Build with the same address, and pair the phone in *Settings > Shared library*
with the code the PC shows:

```bash
flutter build apk --release --dart-define=API_URL=http://100.64.0.5:43817
```

### On a phone, without a PC

Make the files of [the server](https://github.com/Emmanuell87/burbeat-server)
with its `packaging/build_phone.py` (its first lines say what it needs) and add
their folder to `android/local.properties`:

```properties
burbeat.server=C:/somewhere/phone-server
```

An app built that way always uses its own server. A PC is then optional.

### To give it to someone

`tool/build_shared.py` (Windows) and `tool/build_shared_apk.py` (Android) build
it with the server inside, and check that nothing of your PC (addresses, user
name, folders) went in.

## Tests

```bash
flutter test
```

The tests that use the real player (libmpv) need a Windows build of the app and
`ffmpeg`; without them they are skipped.

## Built with

[Flutter](https://flutter.dev) ·
[provider](https://pub.dev/packages/provider) ·
[media_kit](https://pub.dev/packages/media_kit) (playback) ·
[audio_service](https://pub.dev/packages/audio_service) (background playback) ·
[sqflite](https://pub.dev/packages/sqflite)

## Legal

Burbeat is an independent project. It is not affiliated with, endorsed by or
connected to YouTube, Google, or any other service or company; their names
belong to their owners and appear here only to say what works with what.

The project hosts and distributes no music. Songs found by searching come from
YouTube, through the server; using them this way may go against YouTube's terms
of service or the law where you live. Use it only with content you have the
right to use: how you use it is your responsibility.

If you hold rights to something in this repository and believe it shouldn't be
here, please open an issue.

## License

Copyright (C) 2025-2026 Emmanuell87.

The source code is under the [GNU General Public License, version 3](LICENSE):
you may use, change and share it, and whoever shares a changed version has to
share its source code too, under this same license. It comes with no warranty.

Third-party components keep their own licenses: the app lists them in
*Settings > Licenses*. Two of them are worth knowing if you share a build:
libmpv, the playback engine, which `media_kit` downloads when building, and
FFmpeg, inside the server.

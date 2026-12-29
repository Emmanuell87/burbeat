// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

import 'local_server.dart';

/// Adds what isn't a Flutter package to the licenses the app shows: the
/// lyrics' typeface, the sound engine and, when the app comes with its
/// server, everything in it. Read when the page opens, not before.
void registerAppLicenses({Directory? server}) {
  LicenseRegistry.addLicense(() async* {
    for (final (name, asset) in const [
      ('Nunito', 'assets/fonts/nunito/OFL.txt'),
      ('libmpv', 'assets/licenses/libmpv.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString(asset));
    }
    // Those of the libraries inside libmpv: each one's name, then its text.
    // Git may have given the file Windows' line ends.
    final inside = (await rootBundle.loadString(
      'assets/licenses/libmpv_libraries.txt',
    )).replaceAll('\r\n', '\n');
    for (final one in inside.split('\n${'=' * 80}\n')) {
      final end = one.indexOf('\n');
      yield LicenseEntryWithLineBreaks([
        one.substring(0, end),
      ], one.substring(end + 1));
    }
    yield* serverLicenses(server ?? await LocalServer.instance.filledFolder());
  });
}

/// Where the source code is of what the server brings under a license that
/// asks to say so.
final _sources = {
  'FFmpeg':
      'Built from FFmpeg 9.1, unmodified, without its GPL parts, under the '
      'GNU Lesser General Public License, version 2.1 or later. It is a '
      'program apart from the app '
      '(${Platform.isAndroid ? 'libffmpeg.so' : r'server\tools\ffmpeg.exe'}): '
      'you may replace it with your own.\n\n'
      'Its source code: https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz',
  'certifi': 'Its source code: https://github.com/certifi/python-certifi',
};

/// The licenses in the server's [folder]: Python's, its packages' and its
/// tools'. None if this app doesn't come with it.
@visibleForTesting
Stream<LicenseEntry> serverLicenses(Directory folder) async* {
  if (!await folder.exists()) return;
  Stream<LicenseEntry> entry(String name, File file) async* {
    final String text;
    try {
      text = await file.readAsString();
    } on FileSystemException {
      return;
    }
    yield LicenseEntryWithLineBreaks([
      name,
    ], [?_sources[name], text].join('\n\n\n'));
  }

  File at(String a, String b) => File(p.join(folder.path, a, b));
  yield* entry('Python', at('python', 'LICENSE.txt'));
  yield* entry('FFmpeg', at('tools', 'ffmpeg-LICENSE.txt'));
  yield* entry('QuickJS', at('tools', 'qjs-LICENSE.txt'));

  final packages = Directory(p.join(folder.path, 'packages'));
  if (!await packages.exists()) return;
  await for (final info in packages.list()) {
    final name = p.basename(info.path);
    if (info is! Directory || !name.endsWith('.dist-info')) continue;
    final texts = Directory(p.join(info.path, 'licenses'));
    if (!await texts.exists()) continue;
    await for (final f in texts.list(recursive: true)) {
      // "yt_dlp-2026.12.12.dist-info" is yt-dlp.
      if (f is File) {
        yield* entry(name.split('-').first.replaceAll('_', '-'), f);
      }
    }
  }
}

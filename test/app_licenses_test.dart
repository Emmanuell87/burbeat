// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:burbeat/core/platform/app_licenses.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory server;

  setUp(
    () => server = Directory.systemTemp.createTempSync('burbeat_licenses_'),
  );
  tearDown(() => server.deleteSync(recursive: true));

  void write(String path, String text) => File(p.join(server.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  Future<Map<String, String>> read(Stream<LicenseEntry> entries) async => {
    await for (final e in entries)
      e.packages.single: e.paragraphs.map((x) => x.text).join('\n'),
  };

  test('everything in the server is listed', () async {
    write('python/LICENSE.txt', 'PSF license');
    write('tools/ffmpeg-LICENSE.txt', 'LGPL 2.1');
    write('tools/qjs-LICENSE.txt', 'MIT of QuickJS');
    write('packages/yt_dlp-2026.1.1.dist-info/licenses/LICENSE', 'Unlicense');
    write('packages/yt_dlp/x.pyc', '');
    write('packages/none-1.0.dist-info/METADATA', '');

    final all = await read(serverLicenses(server));
    expect(
      all.keys,
      unorderedEquals(['Python', 'FFmpeg', 'QuickJS', 'yt-dlp']),
    );
    expect(all['Python'], 'PSF license');
    expect(all['FFmpeg'], contains('https://ffmpeg.org/releases/'));
    expect(all['FFmpeg'], endsWith('LGPL 2.1'));
  });

  test('without a server, the engine and the typeface still are', () async {
    LicenseRegistry.reset();
    addTearDown(LicenseRegistry.reset);
    registerAppLicenses(server: Directory(p.join(server.path, 'no')));
    final all = await read(LicenseRegistry.licenses);
    expect(all.keys.take(2), ['Nunito', 'libmpv']);
    // What libmpv says it has inside is what's listed.
    final inside = RegExp(r'by name: ([^.]+)\.').firstMatch(all['libmpv']!)!;
    expect(all.keys.skip(2), inside[1]!.split(', '));
    expect(all.keys.skip(2), hasLength(23));
    expect(all['dav1d'], contains('VideoLAN'));
    expect(all['zlib'], contains('Jean-loup Gailly'));
    expect(all['libmpv'], contains('GNU LESSER GENERAL PUBLIC LICENSE'));
    expect(all['libmpv'], contains('github.com/media-kit/libmpv-win32'));
  });
}

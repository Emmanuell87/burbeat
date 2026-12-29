// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/features/downloads/data/util.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const id = 'aBc-eF_HiJ3';
  const canonical = 'https://www.youtube.com/watch?v=$id';

  group('single-song links are accepted', () {
    for (final url in [
      'https://www.youtube.com/watch?v=$id',
      'https://music.youtube.com/watch?v=$id',
      'https://m.youtube.com/watch?v=$id',
      'https://youtube.com/watch?v=$id&t=42',
      // A song opened from a playlist: only the song is downloaded.
      'https://www.youtube.com/watch?v=$id&list=PL123&index=3',
      'https://music.youtube.com/watch?v=$id&list=RDAMVM$id',
      'https://youtu.be/$id',
      'https://youtu.be/$id?si=abc',
      'https://www.youtube.com/shorts/$id',
      'youtube.com/watch?v=$id', // no scheme
      '  https://youtu.be/$id  ', // pasted with spaces
    ]) {
      test(url.trim(), () {
        expect(youtubeVideoId(url), id);
        expect(normalizeWatchUrl(url), canonical);
      });
    }
  });

  group('everything else is rejected', () {
    for (final url in [
      'https://www.youtube.com/playlist?list=PL123',
      'https://music.youtube.com/playlist?list=OLAK5uy_abc',
      'https://music.youtube.com/browse/MPREb_abc', // album
      'https://www.youtube.com/@someartist',
      'https://www.youtube.com/channel/UC123',
      'https://www.youtube.com/watch?v=tooshort',
      'https://www.youtube.com/watch',
      'https://notyoutube.com/watch?v=$id',
      'https://www.youtube.com.evil.com/watch?v=$id',
      'just some text',
    ]) {
      test(url, () {
        expect(youtubeVideoId(url), isNull);
        expect(normalizeWatchUrl(url), isNull);
      });
    }
  });
}

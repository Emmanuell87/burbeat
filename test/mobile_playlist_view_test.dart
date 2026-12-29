// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/core/ui/content_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a playlist length reads in minutes, then hours and minutes', () {
    expect(lengthLabel(29), '0 min');
    expect(lengthLabel(31), '1 min');
    expect(lengthLabel(48 * 60), '48 min');
    expect(lengthLabel(60 * 60), '1 h');
    expect(lengthLabel(72 * 60 + 10), '1 h 12 min');
  });

  test('a song length reads as a clock', () {
    expect(clockLabel(0), '0:00');
    expect(clockLabel(187), '3:07');
    expect(clockLabel(3725), '1:02:05');
  });
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/shells/mobile/views/mobile_home_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the greeting follows the time of day', () {
    String at(int hour) =>
        MobileHomeView.greetingFor(DateTime(2026, 11, 26, hour, 30));

    expect(at(4), 'Good evening');
    expect(at(5), 'Good morning');
    expect(at(11), 'Good morning');
    expect(at(12), 'Good afternoon');
    expect(at(17), 'Good afternoon');
    expect(at(18), 'Good evening');
    expect(at(23), 'Good evening');
  });
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:burbeat/app/navigation/app_navigator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppNavigator nav;
  late int notified;

  setUp(() {
    nav = AppNavigator();
    notified = 0;
    nav.addListener(() => notified++);
  });

  test('starts in the library with nowhere to go', () {
    expect(nav.current.route, AppRoute.library);
    expect(nav.canGoBack, isFalse);
    expect(nav.canGoForward, isFalse);
  });

  test('going somewhere notifies; the same place again does nothing', () {
    expect(nav.goTo(AppRoute.playlists), isTrue);
    expect(notified, 1);
    expect(nav.goTo(AppRoute.playlists), isFalse);
    expect(notified, 1);
  });

  test('back and forward notify only when they move', () {
    nav.goTo(AppRoute.home);
    nav.back();
    expect(nav.current.route, AppRoute.library);
    nav.back(); // nothing before the library
    nav.forward();
    expect(nav.current.route, AppRoute.home);
    nav.forward(); // nothing after
    expect(notified, 3);
  });

  test('leaving a search goes back to the place before it, as a new visit', () {
    nav.go(NavEntry(AppRoute.playlists, playlistId: 7));
    final playlistVisit = nav.current;
    nav.go(NavEntry(AppRoute.search, searchQuery: 'a'));
    nav.go(NavEntry(AppRoute.search, searchQuery: 'b'));
    nav.leaveSearch();
    expect(nav.current.route, AppRoute.playlists);
    expect(nav.current.playlistId, 7);
    expect(nav.current.id, isNot(playlistVisit.id));
  });

  test('leaving a search with nothing before it goes to the library', () {
    final n = AppNavigator(start: AppRoute.search);
    n.leaveSearch();
    expect(n.current.route, AppRoute.library);
  });

  test('forgetting a deleted playlist lands where it was opened from', () {
    nav.goTo(AppRoute.playlists);
    nav.go(NavEntry(AppRoute.playlists, playlistId: 3));
    notified = 0;
    nav.forgetPlaylist(3);
    expect(nav.current.route, AppRoute.playlists);
    expect(nav.current.playlistId, isNull);
    expect(nav.canGoForward, isFalse);
    expect(notified, 1);
  });
}

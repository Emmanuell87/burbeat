// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/widgets.dart';

import '../database/settings_service.dart';
import 'strings.dart';
import 'strings_es.dart';

export 'strings.dart';

/// The languages the app can be in, each with its own name for itself.
enum AppLanguage {
  english('en', 'English', Strings()),
  spanish('es', 'Español', StringsEs());

  const AppLanguage(this.code, this.label, this.strings);

  final String code;
  final String label;
  final Strings strings;

  static AppLanguage byCode(String? code) =>
      values.firstWhere((l) => l.code == code, orElse: () => english);

  /// The language in use.
  static final current = ValueNotifier(english);

  /// Uses the language saved in [settings] (English until one is chosen).
  static void load(SettingsService settings) =>
      current.value = byCode(settings.language);

  /// Changes to this one, keeps it, and rewrites what's on screen: every
  /// widget builds again, so none has to listen for it.
  Future<void> choose(SettingsService settings) async {
    if (current.value == this) return;
    current.value = this;
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
    await settings.setLanguage(code);
  }
}

/// The app's texts in the language in use: `tr.cancel`. Read where they're
/// shown (never kept in a constant or a field), or they'd stay in the
/// language of that moment.
Strings get tr => AppLanguage.current.value.strings;

/// Where the queue comes from, to show it. It's saved, and sent to the other
/// devices, in English ("Library", "Songs"), whatever the language.
({String kind, String name}) placeShown(({String kind, String name}) from) => (
  kind: switch (from.kind) {
    'Home' => tr.home,
    'Library' => tr.library,
    'Playlist' => tr.playlist,
    'Album' => tr.album,
    'Search' => tr.search,
    'Radio' => tr.radio,
    final other => other,
  },
  name: switch ((from.kind, from.name)) {
    ('Library', 'Songs') => tr.songsTab,
    ('Home', 'Recently played') => tr.recentlyPlayed,
    ('Home', 'Most played') => tr.mostPlayed,
    (_, final other) => other,
  },
);

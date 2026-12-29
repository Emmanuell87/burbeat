// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/painting.dart';

import '../platform/form_factor.dart';

/// Every text size in the app, named by the text's role, not by the screen
/// it's on. Change a value here and all text with that role follows.
///
/// Adding one: widgets never write a size of their own, and reuse the role
/// that fits. A new name is only for a new role that should be tuned apart
/// ("if this changes, should that change too?"); never borrow a role just
/// because its number matches.
///
/// The theme (app_theme.dart) feeds these into Material too: list rows
/// (ListTile title/subtitle), plain text, menus. Exceptions, on purpose: the
/// desktop lyrics (sized by the window width) and debug-only readouts.
abstract final class AppTextSize {
  // ── Lists ────────────────────────────────────────────────────────────────
  // A bit larger on the phone layout ([FormFactor.isMobile]): it's read from
  // further away and touched instead of clicked.

  /// First line of a list row (a song's title), and what lines up with it:
  /// sidebar items, menu entries, the phone's search fields.
  static double get rowTitle => FormFactor.isMobile ? 15 : 14;

  /// Second line of a list row: the artist.
  static double get rowSubtitle => FormFactor.isMobile ? 13 : 12;

  // ── General ──────────────────────────────────────────────────────────────

  /// Regular text: search field, messages, chips, the mini player's title.
  static const double body = 14;

  /// Secondary text: artists under a title, counts, durations, toolbar
  /// controls, small notes.
  static const double meta = 12;

  /// Smallest: times beside a progress bar, badges, tab labels, the second
  /// line of cards and of the player bar.
  static const double tiny = 11;

  // ── Titles, smallest to largest ──────────────────────────────────────────

  /// Small bold titles in tight places: playlist cards, the player bar's
  /// song, the queue's sections.
  static const double compactTitle = 13;

  /// A step over body: the app's name, the phone player's artist, headings
  /// of cards and small sheets ("Lyrics", "Sleep timer").
  static const double subtitle = 15;

  /// Titles of panels and menu sheets ("Queue"), and a menu sheet's options.
  static const double title = 16;

  /// Page and section titles on desktop ("Recently Added", "Settings"), and
  /// "Recent searches".
  static const double screenTitle = 17;

  /// Section headings on the phone pages ("Recently added").
  static const double sectionHeading = 20;

  /// The song's title on the phone player.
  static const double playerTitle = 22;

  /// A playlist's name over its cover, on the phone.
  static const double coverTitle = 24;

  /// The big title atop a page: on the phone Home's greeting, "Library",
  /// "Search"; on desktop, what was searched for.
  static const double pageTitle = 26;

  /// The open playlist's name atop its page, on desktop. A name that doesn't
  /// fit on one line steps down to [heroTitleLong].
  static const double heroTitle = 48;

  /// [heroTitle] for a long name (up to two lines).
  static const double heroTitleLong = 32;

  // ── Lyrics (phone) ───────────────────────────────────────────────────────

  /// The line being sung, under the player's artwork.
  static const double lyricInline = 16;

  /// Lines of the lyrics card.
  static const double lyricsCardLine = 18;

  /// Lines of the full-screen lyrics.
  static const double lyricsLine = 21;

  /// The line being sung, in the full-screen lyrics (it grows into it).
  static const double lyricsLineActive = 24;

  /// Lines of the lyrics in place of the artwork, in landscape.
  static const double lyricsPane = 17;

  /// The line being sung there (it grows into it).
  static const double lyricsPaneActive = 20;
}

/// How lyrics look wherever they show: the full lyrics (phone and desktop),
/// the line under the artwork and the lyrics card. Sizes stay in
/// [AppTextSize]; widgets add theirs (and the color) with `copyWith`.
abstract final class LyricsText {
  /// Nunito, bold. It's a variable font, so the weight also goes on its
  /// axis: otherwise it would be drawn at its default weight.
  static const TextStyle style = TextStyle(
    fontFamily: 'Nunito',
    fontWeight: FontWeight.w700,
    fontVariations: [FontVariation('wght', 700)],
  );
}

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

/// Every icon size in the app, named by the icon's role. Change a value here
/// and all icons with that role follow.
///
/// Adding one: widgets never write a size of their own, and reuse the role
/// that fits. A new name is only for a new role that should be tuned apart
/// ("if this changes, should that change too?"); never borrow a role just
/// because its number matches.
///
/// The theme (app_theme.dart) uses [large] as the default for icons that
/// don't name a size. Exceptions, on purpose: icons sized relative to their
/// box (the big artwork placeholder) and debug-only controls.
abstract final class AppIconSize {
  // ── Controls, smallest to largest ────────────────────────────────────────

  /// Clear (×) inside the filter field, the sort arrow in its menu.
  static const double tiny = 14;

  /// Small companions: inside the filter field or a toolbar button, search
  /// history, the player bar's utilities.
  static const double small = 16;

  /// The standard icon button: rows, toolbars, panel headers, menus, the
  /// sidebar, the player bar's transport.
  static const double action = 18;

  /// The desktop top bar: the search field's icon and the import button.
  static const double topBar = 20;

  /// Phone chrome: bottom tabs, page header buttons, a menu sheet's options,
  /// and the Settings rows.
  static const double touch = 22;

  /// Main touch controls (the phone player's side buttons, the mini player's
  /// play, the queue's ≡ handle), swipe-to-delete, and the default for
  /// icons without a size.
  static const double large = 24;

  /// The play icon in a big round button on a phone page.
  static const double roundPlay = 32;

  // ── Phone player transport ───────────────────────────────────────────────

  /// Previous / next.
  static const double playerSkip = 36;

  /// Play / pause (inside its round button).
  static const double playerPlay = 40;

  // ── Logo ─────────────────────────────────────────────────────────────────

  /// The app's logo in the top bar.
  static const double logo = 28;

  // ── Artwork placeholders (no image): by the thumbnail's size ─────────────

  /// In the player bar's and the mini player's thumbnail.
  static const double artBar = 20;

  /// In a queue row's thumbnail (also its hover play button).
  static const double artQueue = 22;

  /// In a list row's thumbnail.
  static const double artRow = 26;

  /// Large: playlist cover, "Lyrics not available".
  static const double artLarge = 40;
}

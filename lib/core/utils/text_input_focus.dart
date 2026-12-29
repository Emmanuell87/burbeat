// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

/// Simple flag tracked by any TextField in the app.
/// Used by global keyboard handlers to suppress hotkeys while typing.
bool _textFieldFocused = false;

bool get isAnyTextFieldFocused => _textFieldFocused;

void setTextFieldFocused(bool focused) {
  _textFieldFocused = focused;
}

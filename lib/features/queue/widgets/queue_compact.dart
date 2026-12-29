// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/widgets.dart';

/// The queue a size smaller, for where there's little height (the phone
/// player in landscape): two-line rows with small artwork, and tighter
/// section headers. Set by [QueueView]'s `compact`.
class QueueCompact extends InheritedWidget {
  const QueueCompact({super.key, required this.compact, required super.child});

  final bool compact;

  /// Whether the queue around [context] is compact (false outside one).
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QueueCompact>()?.compact ??
      false;

  @override
  bool updateShouldNotify(QueueCompact old) => compact != old.compact;
}

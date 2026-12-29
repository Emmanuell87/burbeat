// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';

import '../l10n/language.dart';

/// The bar a message to the user shows in. The one about YouTube's block has
/// a "Why?": it's the one message nobody would understand by itself.
SnackBar messageBar(String text) {
  if (text != tr.youtubeBlocked) return SnackBar(content: Text(text));
  return SnackBar(
    duration: const Duration(seconds: 10),
    content: Builder(
      builder: (context) => Row(
        children: [
          Expanded(child: Text(text)),
          TextButton(
            // As a bar's own action (its colors are the other way around).
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.inversePrimary,
            ),
            onPressed: () {
              final navigator = Navigator.of(context, rootNavigator: true);
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              showYoutubeBlocked(navigator.context);
            },
            child: Text(tr.why),
          ),
        ],
      ),
    ),
  );
}

/// What it means that YouTube blocks this connection, and what to do.
Future<void> showYoutubeBlocked(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    scrollable: true,
    title: Text(tr.youtubeBlockedTitle),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr.youtubeBlockedBody),
          const SizedBox(height: 16),
          Text(tr.youtubeBlockedMeanwhile),
          for (final tip in tr.youtubeBlockedTips)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: Text(tip)),
                ],
              ),
            ),
        ],
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr.gotIt),
      ),
    ],
  ),
);

// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../state/player_state.model.dart';

/// A thin spinning ring around a play button while the player waits for
/// audio ([PlayerStateModel.isLoading]): a streamed song starting.
class LoadingRing extends StatelessWidget {
  const LoadingRing({
    super.key,
    required this.size,
    required this.color,
    required this.child,
  });

  /// Side of the ring (the button's).
  final double size;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final loading = context.select<PlayerStateModel, bool>((p) => p.isLoading);
    return Stack(
      alignment: Alignment.center,
      children: [
        child,
        if (loading)
          IgnorePointer(
            child: SizedBox.square(
              dimension: size,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: color,
                semanticsLabel: tr.loading,
              ),
            ),
          ),
      ],
    );
  }
}

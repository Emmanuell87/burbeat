// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Lays [child] out at least [minWidth] wide, clipping whatever doesn't fit.
///
/// For moments when the available width briefly drops below what the child
/// can handle (e.g. a side panel still animating closed while another one
/// already opened): the child keeps a sane layout and is clipped on the
/// trailing edge, instead of being squeezed into overflow errors.
///
/// The widget tree is the same at every width, so the child's state
/// (scroll positions, etc.) is never rebuilt from scratch.
class MinWidthBox extends StatelessWidget {
  const MinWidthBox({super.key, required this.minWidth, required this.child});

  final double minWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: CustomSingleChildLayout(
      delegate: _MinWidthDelegate(minWidth),
      child: child,
    ),
  );
}

class _MinWidthDelegate extends SingleChildLayoutDelegate {
  const _MinWidthDelegate(this.minWidth);

  final double minWidth;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final width = math.max(constraints.maxWidth, minWidth);
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      minHeight: constraints.minHeight,
      maxHeight: constraints.maxHeight,
    );
  }

  @override
  bool shouldRelayout(_MinWidthDelegate old) => old.minWidth != minWidth;
}

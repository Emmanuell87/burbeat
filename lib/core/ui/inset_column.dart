// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/widgets.dart';

/// Column for a panel's content: every child is inset by [horizontal]
/// except the flexible ones (Expanded/Flexible: the scrollable lists), which
/// run edge to edge so their scrollbar sits on the panel's edge instead of
/// floating [horizontal] px inside it. Lists apply the inset themselves, as
/// their own padding.
class InsetColumn extends StatelessWidget {
  const InsetColumn({
    super.key,
    required this.horizontal,
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.center,
  });

  final double horizontal;
  final List<Widget> children;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final inset = EdgeInsets.symmetric(horizontal: horizontal);
    return Column(
      crossAxisAlignment: crossAxisAlignment,
      children: [
        for (final child in children)
          child is Flexible ? child : Padding(padding: inset, child: child),
      ],
    );
  }
}

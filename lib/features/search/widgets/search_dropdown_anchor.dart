// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';

/// Shows [dropdownBuilder] under [field] while [focusNode] has focus.
///
/// The dropdown lives in the overlay (above the rest of the UI) and follows
/// the field. It shares the text field's tap region, so clicking inside it
/// doesn't count as "tapping outside" (which would unfocus the field and
/// close it before the click lands).
class SearchDropdownAnchor extends StatefulWidget {
  const SearchDropdownAnchor({
    super.key,
    required this.focusNode,
    required this.field,
    required this.dropdownBuilder,
  });

  final FocusNode focusNode;
  final Widget field;

  /// Builds the dropdown for the field's current [width]. Return an empty
  /// box when there is nothing to show.
  final Widget Function(BuildContext context, double width) dropdownBuilder;

  @override
  State<SearchDropdownAnchor> createState() => _SearchDropdownAnchorState();
}

class _SearchDropdownAnchorState extends State<SearchDropdownAnchor> {
  final _portal = OverlayPortalController();
  final _link = LayerLink();

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_syncWithFocus);
  }

  @override
  void didUpdateWidget(covariant SearchDropdownAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_syncWithFocus);
      widget.focusNode.addListener(_syncWithFocus);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_syncWithFocus);
    super.dispose();
  }

  void _syncWithFocus() {
    if (widget.focusNode.hasFocus) {
      _portal.show();
    } else {
      _portal.hide();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (overlayContext) => Positioned(
          width: constraints.maxWidth,
          child: CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomLeft,
            followerAnchor: Alignment.topLeft,
            child: TextFieldTapRegion(
              child: widget.dropdownBuilder(
                overlayContext,
                constraints.maxWidth,
              ),
            ),
          ),
        ),
        child: CompositedTransformTarget(link: _link, child: widget.field),
      ),
    );
  }
}

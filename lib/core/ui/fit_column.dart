// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The two parts of a [FitColumn].
enum FitColumnPart { top, bottom }

/// [top] at the top and [bottom] at the bottom, with the spare room between
/// them. On a screen too short for both (plus [gap]) the two shrink
/// together, everything in proportion (text, buttons, spacing), instead of
/// one piece giving up its room or the rest spilling off.
///
/// Each part is measured as it lays out, so nothing here has to know how
/// tall the parts are. Never grows them past their size.
class FitColumn
    extends SlottedMultiChildRenderObjectWidget<FitColumnPart, RenderBox> {
  const FitColumn({
    super.key,
    required this.top,
    required this.bottom,
    this.gap = 12,
  });

  final Widget top;
  final Widget bottom;

  /// The least room between the two parts.
  final double gap;

  @override
  Iterable<FitColumnPart> get slots => FitColumnPart.values;

  @override
  Widget? childForSlot(FitColumnPart slot) => switch (slot) {
    FitColumnPart.top => top,
    FitColumnPart.bottom => bottom,
  };

  @override
  RenderFitColumn createRenderObject(BuildContext context) =>
      RenderFitColumn(gap: gap);

  @override
  void updateRenderObject(BuildContext context, RenderFitColumn renderObject) {
    renderObject.gap = gap;
  }
}

class RenderFitColumn extends RenderBox
    with SlottedContainerRenderObjectMixin<FitColumnPart, RenderBox> {
  RenderFitColumn({required double gap}) : _gap = gap;

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  /// How much the parts are drawn at (1 = their own size).
  double get scale => _scale;
  double _scale = 1;

  RenderBox? get _top => childForSlot(FitColumnPart.top);
  RenderBox? get _bottom => childForSlot(FitColumnPart.bottom);

  Iterable<RenderBox> get _parts => [?_top, ?_bottom];

  static Offset _offsetOf(RenderBox child) =>
      (child.parentData! as BoxParentData).offset;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    size = constraints.biggest;

    // Both at [width], each as tall as it wants; their height plus the gap.
    double layOut(double width) {
      var height = _gap;
      for (final part in _parts) {
        part.layout(
          BoxConstraints.tightFor(width: width),
          parentUsesSize: true,
        );
        height += part.size.height;
      }
      return height;
    }

    _scale = math.min(1.0, size.height / layOut(size.width));
    // Shrunk, they get the width that fills the box once scaled.
    if (_scale < 1) layOut(size.width / _scale);

    // In the parts' own (unscaled) units.
    final top = _top, bottom = _bottom;
    if (top != null) (top.parentData! as BoxParentData).offset = Offset.zero;
    if (bottom != null) {
      (bottom.parentData! as BoxParentData).offset = Offset(
        0,
        size.height / _scale - bottom.size.height,
      );
    }
  }

  Matrix4 _transformFor(RenderBox child) {
    final o = _offsetOf(child);
    return Matrix4.diagonal3Values(_scale, _scale, 1)
      ..multiply(Matrix4.translationValues(o.dx, o.dy, 0));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void paintParts(PaintingContext context, Offset offset) {
      for (final part in _parts) {
        context.paintChild(part, offset + _offsetOf(part));
      }
    }

    if (_scale == 1) {
      layer = null;
      paintParts(context, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      Matrix4.diagonal3Values(_scale, _scale, 1),
      paintParts,
      oldLayer: layer as TransformLayer?,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transformFor(child));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final part in _parts.toList().reversed) {
      final hit = result.addWithPaintTransform(
        transform: _transformFor(part),
        position: position,
        hitTest: (result, position) => part.hitTest(result, position: position),
      );
      if (hit) return true;
    }
    return false;
  }
}

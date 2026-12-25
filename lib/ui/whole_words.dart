import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Shrinks text only as far as its longest word needs, so that no word breaks
/// in the middle. Lines still break between words, at the size that was asked.
class WholeWords extends SingleChildRenderObjectWidget {
  const WholeWords({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWholeWords();
}

class _RenderWholeWords extends RenderProxyBox {
  double _scale = 1;

  /// The width to lay the text out in, and what to scale it by afterwards.
  (double, double) _fit(double available) {
    final word = child!.getMinIntrinsicWidth(double.infinity).ceilToDouble();
    final width = math.max(available, word);
    return (width, width.isFinite && width > 0 ? available / width : 1);
  }

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMinIntrinsicHeight(double width) {
    final (inner, scale) = _fit(width);
    return child!.getMinIntrinsicHeight(inner) * scale;
  }

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final (inner, scale) = _fit(constraints.maxWidth);
    return constraints.constrain(
      child!.getDryLayout(BoxConstraints(maxWidth: inner)) * scale,
    );
  }

  @override
  void performLayout() {
    final (inner, scale) = _fit(constraints.maxWidth);
    _scale = scale;
    child!.layout(BoxConstraints(maxWidth: inner), parentUsesSize: true);
    size = constraints.constrain(child!.size * scale);
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final distance = child!.getDistanceToActualBaseline(baseline);
    return distance == null ? null : distance * _scale;
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.scaleByDouble(_scale, _scale, 1, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      return super.paint(context, offset);
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      Matrix4.diagonal3Values(_scale, _scale, 1),
      super.paint,
      oldLayer: layer as TransformLayer?,
    );
  }
}

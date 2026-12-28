import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// 画在整个物理像素上的一圈线。
///
/// 字号、窗口尺寸带小数时，一块的位置和高度常常不是整数：1 宽的线会摊到两排像素上，变成两条淡的线，
/// 上下两条还可能一深一浅。这里画之前先把四条边移到最近的物理像素上，线的宽度也取整数个（至少一个）。
/// 只移线，不移里面的东西，也不改大小。
///
/// [decoration] 只用 `borderRadius` 和四边一样的 `border`。
class PixelBorder extends DecoratedBox {
  const PixelBorder({super.key, required BoxDecoration super.decoration, super.child})
    : super(position: DecorationPosition.foreground);

  @override
  RenderDecoratedBox createRenderObject(BuildContext context) => _RenderPixelBorder(
    decoration: decoration,
    position: position,
    configuration: createLocalImageConfiguration(context),
  );
}

class _RenderPixelBorder extends RenderDecoratedBox {
  _RenderPixelBorder({required super.decoration, super.position, super.configuration});

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child case final child?) context.paintChild(child, offset);
    final box = decoration as BoxDecoration;
    final side = (box.border! as Border).top;
    if (side.style == BorderStyle.none || side.width == 0) return;
    final dpr = configuration.devicePixelRatio ?? 1;
    double snap(double v) => (v * dpr).roundToDouble() / dpr;
    // 从窗口左上角算起才知道落在哪一排像素；画的时候再换回这一层的坐标
    final at = localToGlobal(Offset.zero);
    final rect = Rect.fromLTRB(
      snap(at.dx),
      snap(at.dy),
      snap(at.dx + size.width),
      snap(at.dy + size.height),
    ).shift(offset - at);
    final width = (side.width * dpr).round().clamp(1, 1 << 16) / dpr;
    Border.all(
      color: side.color,
      width: width,
    ).paint(context.canvas, rect, borderRadius: box.borderRadius?.resolve(configuration.textDirection));
  }
}

/// 居中，但上下的位置取整个物理像素：剩下的高度是单数时 [Center] 会把里面的东西放在半个像素上，
/// 按钮的上下边就糊。
class PixelCenter extends Center {
  const PixelCenter({super.key, super.child});

  @override
  RenderPositionedBox createRenderObject(BuildContext context) =>
      _RenderPixelCenter(dpr: MediaQuery.devicePixelRatioOf(context), textDirection: Directionality.maybeOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderPositionedBox renderObject) {
    super.updateRenderObject(context, renderObject);
    (renderObject as _RenderPixelCenter).dpr = MediaQuery.devicePixelRatioOf(context);
  }
}

class _RenderPixelCenter extends RenderPositionedBox {
  _RenderPixelCenter({required this._dpr, super.textDirection});

  double _dpr;
  set dpr(double value) {
    if (_dpr == value) return;
    _dpr = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    super.performLayout();
    if (child == null) return;
    final data = child!.parentData! as BoxParentData;
    data.offset = Offset(data.offset.dx, (data.offset.dy * _dpr).floorToDouble() / _dpr);
  }
}

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 一句说明，右边跟着一组控件。
///
/// 说明在剩下的宽度里不超过两行时，两样排在同一行（说明在前、控件靠后、上下居中）。
/// 超过两行（窄屏、英文、大字号）时说明独占一行，控件换到下一行、靠后。这样说明不会
/// 被挤成一长条，这一行也不会溢出。
class NoteWithControls extends MultiChildRenderObjectWidget {
  NoteWithControls({super.key, required Widget note, Widget? controls, this.gap = 0})
    : super(children: [note, ?controls]);

  /// 同一行时说明和控件之间至少留的空。
  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderNoteWithControls(gap, Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) {
    (renderObject as _RenderNoteWithControls)
      ..gap = gap
      ..textDirection = Directionality.of(context);
  }
}

class _NoteParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderNoteWithControls extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _NoteParentData>, RenderBoxContainerDefaultsMixin<RenderBox, _NoteParentData> {
  _RenderNoteWithControls(this._gap, this._textDirection);

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _NoteParentData) child.parentData = _NoteParentData();
  }

  @override
  void performLayout() {
    final note = firstChild!;
    final controls = childAfter(note);
    final width = constraints.maxWidth;
    final ltr = _textDirection == TextDirection.ltr;
    if (controls == null) {
      note.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
      (note.parentData! as _NoteParentData).offset = Offset(ltr ? 0 : width - note.size.width, 0);
      size = constraints.constrain(Size(width, note.size.height));
      return;
    }
    controls.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    final room = width - controls.size.width - _gap;
    // 一行字有多高：不限宽时的高
    final oneLine = note.getMinIntrinsicHeight(double.infinity);
    var sameRow = room > 0;
    if (sameRow) {
      note.layout(BoxConstraints(maxWidth: room), parentUsesSize: true);
      sameRow = note.size.height <= oneLine * 2 + 0.5;
    }
    final noteData = note.parentData! as _NoteParentData;
    final controlsData = controls.parentData! as _NoteParentData;
    if (sameRow) {
      final height = math.max(note.size.height, controls.size.height);
      noteData.offset = Offset(ltr ? 0 : width - note.size.width, (height - note.size.height) / 2);
      controlsData.offset = Offset(ltr ? width - controls.size.width : 0, (height - controls.size.height) / 2);
      size = constraints.constrain(Size(width, height));
    } else {
      note.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
      noteData.offset = Offset(ltr ? 0 : width - note.size.width, 0);
      controlsData.offset = Offset(ltr ? width - controls.size.width : 0, note.size.height);
      size = constraints.constrain(Size(width, note.size.height + controls.size.height));
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
}

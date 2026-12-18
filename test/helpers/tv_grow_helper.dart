import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 一块（[block] 下面第一个 [TvSurface]）画出来的范围：拿到焦点放大以后的矩形。
Rect paintedRectOf(WidgetTester tester, Finder block) {
  final surface = find.descendant(of: block, matching: find.byType(TvSurface), matchRoot: true).first;
  return tester.getRect(find.descendant(of: surface, matching: find.byType(CustomPaint)).first);
}

/// 包着 [block] 的最近一层滚动区域的可见范围（超出的部分被它切掉）。
Rect viewportRectOf(WidgetTester tester, Finder block) =>
    tester.getRect(find.ancestor(of: block, matching: find.byType(Scrollable)).first);

/// 拿到焦点放大后，这一块整个还在滚动区域里面，没有哪一边被切掉。
void expectNotClipped(WidgetTester tester, Finder block) {
  final painted = paintedRectOf(tester, block);
  final viewport = viewportRectOf(tester, block);
  const e = 0.01;
  expect(painted.left, greaterThanOrEqualTo(viewport.left - e), reason: '左边被切掉：$painted 在 $viewport 里');
  expect(painted.top, greaterThanOrEqualTo(viewport.top - e), reason: '上边被切掉：$painted 在 $viewport 里');
  expect(painted.right, lessThanOrEqualTo(viewport.right + e), reason: '右边被切掉：$painted 在 $viewport 里');
  expect(painted.bottom, lessThanOrEqualTo(viewport.bottom + e), reason: '下边被切掉：$painted 在 $viewport 里');
}

/// [block] 是列表的最后一项：列表滚到底，它下面露出安全区那么宽的留白，不贴着屏幕底边。
void expectListEnd(WidgetTester tester, Finder block) {
  final surface = find.descendant(of: block, matching: find.byType(TvSurface), matchRoot: true).first;
  final position = Scrollable.of(tester.element(surface)).position;
  expect(position.maxScrollExtent, greaterThan(0), reason: '列表一屏就放得下，测不出滚动');
  expect(position.pixels, position.maxScrollExtent, reason: '没有滚到底');
  final screen = tester.view.physicalSize.height / tester.view.devicePixelRatio;
  expect(tester.getRect(surface).bottom, lessThanOrEqualTo(screen - TvStyle.pageBottom + 0.01), reason: '下面没有留出安全区');
}

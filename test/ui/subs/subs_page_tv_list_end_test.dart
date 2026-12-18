import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/tv_grow_helper.dart';
import 'subs_page_tv_harness.dart';

/// 订阅一屏放不下时，焦点走到最后一项「添加订阅」：列表滚到底，下面留出安全区。
void main() {
  const down = LogicalKeyboardKey.arrowDown;
  final add = find.byKey(const ValueKey('tv-web-import-entry'));

  void expectAddAtEnd(WidgetTester tester) {
    final surface = find.descendant(of: add, matching: find.byType(TvSurface));
    expect(Focus.of(tester.element(surface)).hasPrimaryFocus, isTrue);
    expectListEnd(tester, add);
  }

  testWidgets('从最后一张卡片按 ↓', (tester) async {
    await pumpSubsTv(tester, ids: [1, 2, 3, 4, 5], currentId: 3);
    await press(tester, down, 3);
    expectAddAtEnd(tester);
  });

  testWidgets('从最后一个「删除」按 ↓', (tester) async {
    await pumpSubsTv(tester, ids: [1, 2, 3, 4, 5], currentId: 3);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, down, 6);
    expectAddAtEnd(tester);
  });
}

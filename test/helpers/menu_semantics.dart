import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// 右键菜单里名为 [label] 的一项，读屏上是 [row] 这一行自己的自定义操作：挂在行里第一块
/// [Pressable]（拿键盘和读屏焦点的那一块）的语义节点上，不落到外面的列表。
/// 要先 `tester.ensureSemantics()`。
void expectMenuActionOnRow(WidgetTester tester, Finder row, String label) {
  final node = tester.getSemantics(find.descendant(of: row, matching: find.byType(Pressable)).first);
  final data = node.getSemanticsData();
  expect(data.hasAction(SemanticsAction.tap), isTrue, reason: '取到的不是这一行自己的节点');
  expect(data.hasAction(SemanticsAction.customAction), isTrue, reason: '这一行没有自定义操作');
  expect(
    data.customSemanticsActionIds,
    contains(CustomSemanticsAction.getIdentifier(CustomSemanticsAction(label: label))),
    reason: '这一行的自定义操作里没有「$label」',
  );
}

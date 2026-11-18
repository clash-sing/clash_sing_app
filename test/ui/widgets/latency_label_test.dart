import 'package:clash_sing_app/src/ui/widgets/latency_label.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// LatencyLabel 测试：首页节点卡与节点页共用的延迟显示。
/// 没有测速结果（urlTestTime == 0）显示「--」，不显示「0ms」。
void main() {
  Future<void> pump(WidgetTester tester, {required int time, required int delay}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: LatencyLabel(urlTestTime: time, urlTestDelay: delay)),
        ),
      ),
    );
  }

  testWidgets('没有测速结果时显示「--」，不显示 0ms', (tester) async {
    await pump(tester, time: 0, delay: 0);

    expect(find.text('0ms'), findsNothing);
    expect(find.textContaining('--'), findsOneWidget);
  });

  testWidgets('有测速结果时显示毫秒数', (tester) async {
    await pump(tester, time: 1700000000, delay: 83);

    expect(find.text('83ms'), findsOneWidget);
  });
}

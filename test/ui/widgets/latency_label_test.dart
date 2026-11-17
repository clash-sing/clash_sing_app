import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/ui/widgets/latency_label.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// LatencyLabel 测试：首页节点卡与节点页共用的延迟显示。
/// 1. 没有测速结果（urlTestTime == 0）显示「--」，不显示「0ms」；
/// 2. 有结果时显示毫秒数，并带一个按档位着色的圆点。
void main() {
  Future<void> pump(WidgetTester tester, {required int time, required int delay}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: Center(child: LatencyLabel(urlTestTime: time, urlTestDelay: delay)),
        ),
      ),
    );
  }

  Color? dotColor(WidgetTester tester) {
    final dot = find.byKey(LatencyLabel.dotKey);
    if (dot.evaluate().isEmpty) return null;
    return (tester.widget<DecoratedBox>(dot).decoration as BoxDecoration).color;
  }

  final colors = lightTheme.extension<AppColors>()!;

  testWidgets('没有测速结果时显示「--」，不显示 0ms，也没有档位圆点', (tester) async {
    await pump(tester, time: 0, delay: 0);

    expect(find.text('0ms'), findsNothing);
    expect(find.textContaining('--'), findsOneWidget);
    expect(dotColor(tester), isNull);
  });

  testWidgets('延迟低于 250ms：显示毫秒数，圆点是低延迟色', (tester) async {
    await pump(tester, time: 1700000000, delay: 83);

    expect(find.text('83ms'), findsOneWidget);
    expect(dotColor(tester), colors.latencyLow);
  });

  testWidgets('延迟 250–399ms：圆点是中延迟色', (tester) async {
    await pump(tester, time: 1700000000, delay: 320);

    expect(find.text('320ms'), findsOneWidget);
    expect(dotColor(tester), colors.latencyMedium);
  });

  testWidgets('延迟 400ms 及以上：圆点是高延迟色', (tester) async {
    await pump(tester, time: 1700000000, delay: 548);

    expect(find.text('548ms'), findsOneWidget);
    expect(dotColor(tester), colors.latencyHigh);
  });
}

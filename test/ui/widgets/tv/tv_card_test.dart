import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // 固定种子色：让「聚焦描边 = primary」断言有确定参照
  const seedColor = Color(0xFF6750A4);
  final expectedPrimary = ColorScheme.fromSeed(seedColor: seedColor).primary;

  // Boilerplate：material_ui 的 MaterialApp + Scaffold，保证 Theme 可用
  // （TvCard 取的是 material_ui 的 Theme.of，须由同一库的 MaterialApp 提供主题）
  Future<void> pumpCard(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: seedColor),
        ),
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  // 从 TvCard 子树的 DecoratedBox 上取 Border（实现用 AnimatedContainer 的
  // BoxDecoration 承载描边；未聚焦时也存在 outlineVariant 细描边）
  Border? focusBorderOf(WidgetTester tester) {
    final decoratedBoxes = tester.widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(TvCard),
        matching: find.byType(DecoratedBox),
      ),
    );
    for (final box in decoratedBoxes) {
      final decoration = box.decoration;
      if (decoration is BoxDecoration && decoration.border is Border) {
        return decoration.border! as Border;
      }
    }
    return null;
  }

  testWidgets('TvCard 可获得焦点且聚焦后出现描边', (tester) async {
    // 提供 onActivate：卡片可聚焦性与 onActivate 联动（enabled 跟随回调非空），
    // 实际使用中可聚焦卡片必有激活回调
    await pumpCard(
      tester,
      TvCard(onActivate: () {}, child: const Text('卡片内容')),
    );

    // 初始无焦点：仅普通细描边，颜色不是 primary
    final initial = focusBorderOf(tester);
    expect(initial, isNotNull);
    expect(initial!.top.color, isNot(expectedPrimary));

    // tap 使其获得焦点（TvCard 内部点击即 requestFocus）
    await tester.tap(find.byType(TvCard));
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('卡片内容'))).hasFocus,
      isTrue,
      reason: 'tap 后 TvCard 应持有焦点',
    );

    // 聚焦后出现 primary 描边，宽度为 TvStyle.focusBorderWidth
    final focused = focusBorderOf(tester);
    expect(focused, isNotNull);
    expect(focused!.top.color, expectedPrimary);
    expect(focused.top.width, TvStyle.focusBorderWidth);
  });

  testWidgets('OK 键（Enter/Select）触发 onActivate', (tester) async {
    var activations = 0;
    await pumpCard(
      tester,
      TvCard(onActivate: () => activations++, child: const Text('卡片内容')),
    );

    // tap 聚焦并触发一次点击激活（接口约定：点击触发 onActivate）
    await tester.tap(find.byType(TvCard));
    await tester.pumpAndSettle();
    expect(activations, 1, reason: '点击应触发 onActivate');

    // 重置计数后仅按 OK（select）键，单独验证遥控器 OK 路径
    activations = 0;
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(activations, 1, reason: 'OK（select）键应触发 onActivate');
  });
}

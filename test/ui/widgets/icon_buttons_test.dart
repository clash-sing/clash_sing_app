import 'package:clash_sing_app/src/ui/widgets/circle_button.dart';
import 'package:clash_sing_app/src/ui/widgets/square_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// SquareButton / CircleButton 测试：
/// 1. 点击区不小于 Android 的 48dp 下限（外观仍是 32dp）；
/// 2. 传入 tooltip 后有可读的名称（长按提示 + 读屏标签）；
/// 3. 点击区内、外观之外的位置也能触发 onPressed。
void main() {
  // 项目用的是 material_ui 包里的 Tooltip，flutter_test 的 find.byTooltip
  // 只认 flutter/material.dart 的 Tooltip，所以自己按 message 查
  Finder tooltipFinder(String message) =>
      find.byWidgetPredicate((w) => w is Tooltip && w.message == message);

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  group('SquareButton', () {
    testWidgets('点击区至少 48×48，外观保持 32×32', (tester) async {
      await pump(tester, SquareButton(icon: Icons.speed, onPressed: () {}));

      final size = tester.getSize(find.byType(SquareButton));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(tester.getSize(find.byType(Ink)), const Size(32, 32));
    });

    testWidgets('点在外观之外、点击区之内也触发 onPressed', (tester) async {
      var taps = 0;
      await pump(tester, SquareButton(icon: Icons.speed, onPressed: () => taps++));

      final rect = tester.getRect(find.byType(SquareButton));
      await tester.tapAt(rect.topLeft + const Offset(3, 3));

      expect(taps, 1);
    });

    testWidgets('传入 tooltip 后有长按提示，读屏读出名称与按钮角色', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        SquareButton(icon: Icons.speed, tooltip: '测速', onPressed: () {}),
      );

      expect(tooltipFinder('测速'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('测速')),
        matchesSemantics(
          label: '测速',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('禁用时读屏读出不可用，且没有点击动作', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const SquareButton(icon: Icons.speed, tooltip: '测速'));

      expect(
        tester.getSemantics(find.bySemanticsLabel('测速')),
        matchesSemantics(label: '测速', isButton: true, hasEnabledState: true, isEnabled: false),
      );
      handle.dispose();
    });
  });

  group('CircleButton', () {
    testWidgets('点击区至少 48×48，外观保持 32×32', (tester) async {
      await pump(tester, CircleButton(icon: Icons.sync, onPressed: () {}));

      final size = tester.getSize(find.byType(CircleButton));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(tester.getSize(find.byType(Ink)), const Size(32, 32));
    });

    testWidgets('点在外观之外、点击区之内也触发 onPressed', (tester) async {
      var taps = 0;
      await pump(tester, CircleButton(icon: Icons.sync, onPressed: () => taps++));

      final rect = tester.getRect(find.byType(CircleButton));
      await tester.tapAt(rect.topLeft + const Offset(3, 3));

      expect(taps, 1);
    });

    testWidgets('传入 tooltip 后有长按提示，读屏读出名称与按钮角色', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        CircleButton(icon: Icons.sync, tooltip: '更新订阅', onPressed: () {}),
      );

      expect(tooltipFinder('更新订阅'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('更新订阅')),
        matchesSemantics(
          label: '更新订阅',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });
  });
}

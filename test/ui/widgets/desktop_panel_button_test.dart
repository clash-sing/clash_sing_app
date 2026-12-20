import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 对话框右下角的键跟着系统字号长高：那一排不是写死高度的，字不贴到胶囊的上下边。
void main() {
  Future<double> buttonHeight(WidgetTester tester, double textScale) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light, connected: false),
        home: MediaQuery(
          data: MediaQueryData(size: const Size(800, 600), textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: DesktopPanel(
              name: 'sample',
              title: '安装服务',
              actions: [
                DesktopPanelButton(label: '取消', onTap: () {}),
                DesktopPanelButton(label: '安装', primary: true, onTap: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    // 看得见的那一块：胶囊形状的底
    final body = find.descendant(
      of: find.widgetWithText(DesktopPanelButton, '安装'),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is ShapeDecoration &&
            (w.decoration! as ShapeDecoration).shape is StadiumBorder,
      ),
    );
    expect(body, findsOneWidget);
    expect(tester.takeException(), isNull);
    return tester.getSize(body).height;
  }

  testWidgets('鼠标操作的平台：1.5 倍字号时键比 1 倍时高', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final normal = await buttonHeight(tester, 1);
      final large = await buttonHeight(tester, 1.5);
      expect(large, greaterThan(normal));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

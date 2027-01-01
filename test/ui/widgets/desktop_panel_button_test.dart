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

  /// 看得见的那一块有多大：胶囊形状的底。
  Size visible(WidgetTester tester, String label) => tester.getSize(
    find.descendant(
      of: find.widgetWithText(DesktopPanelButton, label),
      matching: find.byWidgetPredicate(
        (w) => w is Container && w.decoration is ShapeDecoration && (w.decoration! as ShapeDecoration).shape is StadiumBorder,
      ),
    ),
  );

  Future<void> pumpPanel(WidgetTester tester, List<String> labels, {double textScale = 1}) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(Brightness.light, connected: false),
      home: MediaQuery(
        data: MediaQueryData(size: const Size(800, 600), textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: DesktopPanel(
            name: 'sample',
            title: '标题',
            actions: [for (final label in labels) DesktopPanelButton(label: label, primary: label == labels.last, onTap: () {})],
          ),
        ),
      ),
    ),
  );

  for (final labels in [
    ['取消', '更新'],
    ['取消', '启动服务'],
    ['Cancel', 'Update'],
    ['OK', 'Continue'],
  ]) {
    testWidgets('一排键一样大，词的长短不影响：$labels', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pumpPanel(tester, labels);
        final (first, last) = (visible(tester, labels.first), visible(tester, labels.last));
        expect(first, last);
        // 两个字的键也不缩成一小块
        expect(first.width, greaterThanOrEqualTo(80));
        expect(tester.getTopLeft(find.text(labels.first)).dy, tester.getTopLeft(find.text(labels.last)).dy);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('照最长的词取齐后一行放不下：各按自己的词取宽度，仍在一行、一样高', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      const labels = ['Cancel', 'Restart now'];
      await pumpPanel(tester, labels);
      final (first, last) = (visible(tester, labels.first), visible(tester, labels.last));
      expect(first.width, lessThan(last.width));
      expect(first.height, last.height);
      expect(tester.getTopLeft(find.text(labels.first)).dy, tester.getTopLeft(find.text(labels.last)).dy);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('字号很大、一行放不下时换行，不出界，上下两颗一样宽', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpPanel(tester, ['Cancel', 'Restart now'], textScale: 2);
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.text('Cancel')).dy, greaterThan(tester.getBottomLeft(find.text('Restart now')).dy));
      expect(visible(tester, 'Cancel').width, visible(tester, 'Restart now').width);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('App 里的字放大 1.1 倍：键的高度是整数，上下边不发虚', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpPanel(tester, ['取消', '更新'], textScale: 1.1);
      final height = visible(tester, '取消').height;
      expect(height, height.roundToDouble());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

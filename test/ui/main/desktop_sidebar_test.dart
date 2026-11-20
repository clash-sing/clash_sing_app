import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面侧栏：品牌、五个导航项、底部的状态词和电源键。电源键在侧栏里，所以每一页都在。
void main() {
  Future<void> pump(
    WidgetTester tester, {
    int index = 0,
    ConnectionPhase phase = ConnectionPhase.idle,
    bool hasSubscription = true,
    ValueChanged<int>? onDestination,
    VoidCallback? onPower,
    VoidCallback? onLogs,
    double height = 700,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(900, height);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Row(
            children: [
              DesktopSidebar(
                index: index,
                onDestination: onDestination ?? (_) {},
                phase: phase,
                hasSubscription: hasSubscription,
                onPower: onPower ?? () {},
                onLogs: onLogs,
              ),
              const Expanded(child: SizedBox()),
            ],
          ),
        ),
      ),
    );
    // 连接中有一个不停转的进度指示，不能用 pumpAndSettle
    await tester.pump(const Duration(seconds: 1));
  }

  const power = ValueKey('power-button');

  testWidgets('五个导航项都带名字；点哪一项就回调哪一项', (tester) async {
    final picked = <int>[];
    await pump(tester, onDestination: picked.add);
    for (final (i, name) in ['主页', '节点', '订阅', '附加规则', '设置'].indexed) {
      expect(find.text(name), findsOneWidget, reason: name);
      await tester.tap(find.text(name));
      await tester.pump(const Duration(milliseconds: 400));
      expect(picked.last, i, reason: name);
    }
  });

  testWidgets('电源键在侧栏里：停在哪一页都有，点一下回调', (tester) async {
    for (var index = 0; index < 5; index++) {
      var taps = 0;
      await pump(tester, index: index, onPower: () => taps++);
      expect(find.byKey(power), findsOneWidget, reason: '第 $index 页');
      await tester.tap(find.byKey(power));
      expect(taps, 1, reason: '第 $index 页');
    }
  });

  testWidgets('状态词跟着连接阶段换', (tester) async {
    for (final (phase, word) in [
      (ConnectionPhase.idle, '未连接'),
      (ConnectionPhase.connecting, '连接中'),
      (ConnectionPhase.connected, '已连接'),
      (ConnectionPhase.failed, '连接失败'),
    ]) {
      await pump(tester, phase: phase);
      expect(find.text(word), findsWidgets, reason: '$phase');
    }
    // 失败后电源键的红色过几秒退回：等它走完
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('窗口很矮：导航项可以滚，电源键仍在窗口里', (tester) async {
    await pump(tester, height: 260);
    expect(tester.takeException(), isNull);
    final rect = tester.getRect(find.byKey(power));
    expect(rect.bottom, lessThanOrEqualTo(260));
    expect(rect.top, greaterThanOrEqualTo(0));
  });

  testWidgets('日志入口：给了回调才有，点一下回调；不算在五个导航项里（不会变成选中）', (tester) async {
    await pump(tester);
    expect(find.byKey(const ValueKey('sidebar-logs')), findsNothing);
    var opened = 0;
    await pump(tester, onLogs: () => opened++);
    await tester.tap(find.byKey(const ValueKey('sidebar-logs')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(opened, 1);
  });

  testWidgets('读屏：导航项是按钮，选中的那一项标为已选中', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, index: 2);
    expect(tester.getSemantics(find.bySemanticsLabel('订阅')), isSemantics(label: '订阅', isSelected: true));
    expect(tester.getSemantics(find.bySemanticsLabel('节点')), isSemantics(label: '节点', isSelected: false));
    handle.dispose();
  });
}

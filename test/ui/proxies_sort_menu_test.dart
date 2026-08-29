import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 排序菜单（buildProxiesSortMenuItems）的布局行为测试：
/// 1. 当前排序模式项行首显示勾选图标；
/// 2. 菜单项内容整体水平居中（左侧勾选图标与行尾图标的留白对称），
///    不被勾选图标占位挤向右侧。
void main() {
  Future<void> openMenu(WidgetTester tester, {required ProxiesSortMode currentMode}) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: PopupMenuButton<ProxiesSortMode>(
            initialValue: currentMode,
            itemBuilder: (context) =>
                buildProxiesSortMenuItems(context: context, currentMode: currentMode),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(PopupMenuButton<ProxiesSortMode>));
    await tester.pumpAndSettle();
  }

  testWidgets('当前排序模式项行首显示勾选图标，其余项不显示', (tester) async {
    await openMenu(tester, currentMode: ProxiesSortMode.name);

    expect(find.byIcon(Icons.done), findsOneWidget);
  });

  testWidgets('菜单项内容水平居中，勾选图标不把内容挤向右侧', (tester) async {
    await openMenu(tester, currentMode: ProxiesSortMode.def);

    // 前提：勾选图标已渲染在 def 项行首
    expect(find.byIcon(Icons.done), findsOneWidget);

    final itemRect = tester.getRect(find.byKey(const ValueKey('sort-item-default')));
    final doneRect = tester.getRect(find.byIcon(Icons.done));
    final tailRect = tester.getRect(find.byIcon(Icons.reorder));
    final leftGap = doneRect.left - itemRect.left;
    final rightGap = itemRect.right - tailRect.right;
    expect(
      (leftGap - rightGap).abs() < 1.0,
      isTrue,
      reason: '行首勾选图标左缘与行尾图标右缘的留白应对称，实际左 $leftGap / 右 $rightGap',
    );
  });
}

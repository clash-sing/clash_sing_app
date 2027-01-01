import 'package:clash_sing_app/main.dart' show navigatorKey;
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/main/destop/main_page_desktop.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_rig.dart';

/// 菜单栏的「文件 → 添加订阅…」：打开添加订阅。上面盖着的页自己决定能不能关。
void main() {
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

  Future<ShellRig> pump(WidgetTester tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1000);
    return rig;
  }

  testWidgets('上面没有别的页：打开添加订阅，后面还是原来那一页', (tester) async {
    await pump(tester);
    desktopAddSubscriptionRequest.value++;
    await tester.pumpAndSettle();
    expect(find.text('添加订阅的页'), findsOneWidget);
    final shell = tester.widget<MainPageDesktop>(find.byType(MainPageDesktop, skipOffstage: false));
    expect(shell.navigationShell.currentIndex, 0);
  }, variant: macOS);

  testWidgets('正开着编辑订阅：关掉它，打开添加订阅', (tester) async {
    await pump(tester);
    navigatorKey.currentContext!.push('/subscription/3');
    await tester.pumpAndSettle();
    expect(find.text('编辑订阅的页'), findsOneWidget);
    desktopAddSubscriptionRequest.value++;
    await tester.pumpAndSettle();
    expect(find.text('编辑订阅的页', skipOffstage: false), findsNothing);
    expect(find.text('添加订阅的页'), findsOneWidget);
  }, variant: macOS);

  testWidgets('已经在添加订阅：原样留着，不关掉重开（填了一半的不丢）', (tester) async {
    await pump(tester);
    navigatorKey.currentContext!.push(AppRouter.editSub);
    await tester.pumpAndSettle();
    final before = tester.element(find.text('添加订阅的页'));
    desktopAddSubscriptionRequest.value++;
    await tester.pumpAndSettle();
    expect(tester.element(find.text('添加订阅的页')), same(before));
    Navigator.of(before).pop();
    await tester.pumpAndSettle();
    expect(find.text('添加订阅的页', skipOffstage: false), findsNothing, reason: '没有多开一层');
  }, variant: macOS);

  testWidgets('上面的表单不让关：它留着，不打开', (tester) async {
    await pump(tester);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const PopScope(canPop: false, child: Scaffold(body: Text('没保存的表单'))),
      ),
    );
    await tester.pumpAndSettle();
    desktopAddSubscriptionRequest.value++;
    await tester.pumpAndSettle();
    expect(find.text('没保存的表单'), findsOneWidget);
    expect(find.text('添加订阅的页'), findsNothing);
  }, variant: macOS);
}

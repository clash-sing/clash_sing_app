import 'package:clash_sing_app/main.dart' show navigatorKey;
import 'package:clash_sing_app/src/ui/main/destop/main_page_desktop.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_rig.dart';

/// 菜单栏的「Settings…（⌘,）」：切到设置页。上面盖着的页自己决定能不能关（表单没保存时要先问）。
void main() {
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

  int branch(WidgetTester tester) =>
      tester.widget<MainPageDesktop>(find.byType(MainPageDesktop, skipOffstage: false)).navigationShell.currentIndex;

  Future<void> cover(WidgetTester tester, Widget page) async {
    navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
    await tester.pumpAndSettle();
  }

  testWidgets('上面没有别的页：切到设置页', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1000);
    desktopSettingsRequest.value++;
    await tester.pumpAndSettle();
    expect(branch(tester), 4);
  }, variant: macOS);

  testWidgets('上面的页可以关：关掉它，切到设置页', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1000);
    await cover(tester, const Scaffold(body: Text('二级页')));
    desktopSettingsRequest.value++;
    await tester.pumpAndSettle();
    expect(find.text('二级页'), findsNothing);
    expect(branch(tester), 4);
  }, variant: macOS);

  testWidgets('上面的表单不让关：它留着并收到返回请求，不切页', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1000);
    var asked = 0;
    await cover(
      tester,
      PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) => asked += didPop ? 0 : 1,
        child: const Scaffold(body: Text('没保存的表单')),
      ),
    );
    desktopSettingsRequest.value++;
    await tester.pumpAndSettle();
    expect(find.text('没保存的表单'), findsOneWidget);
    expect(asked, 1);
    navigatorKey.currentState!.popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();
    expect(branch(tester), 0);
  }, variant: macOS);

  testWidgets('上面盖着两层，都可以关：一次就都关掉，切到设置页', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1000);
    await cover(tester, const Scaffold(body: Text('二级页')));
    await cover(tester, const Scaffold(body: Text('三级页')));
    desktopSettingsRequest.value++;
    await tester.pumpAndSettle();
    expect(find.text('三级页'), findsNothing);
    expect(find.text('二级页', skipOffstage: false), findsNothing, reason: '下面那一层也要关掉');
    expect(branch(tester), 4);
  }, variant: macOS);

  testWidgets('上面一层可以关、下面的表单不让关：关掉上面的，表单留着并收到一次返回请求，不切页', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1000);
    var asked = 0;
    await cover(
      tester,
      PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) => asked += didPop ? 0 : 1,
        child: const Scaffold(body: Text('没保存的表单')),
      ),
    );
    await cover(tester, const Scaffold(body: Text('三级页')));
    desktopSettingsRequest.value++;
    await tester.pumpAndSettle();
    expect(find.text('三级页'), findsNothing);
    expect(find.text('没保存的表单'), findsOneWidget);
    expect(asked, 1, reason: '下面的表单要收到恰好一次返回请求');
    navigatorKey.currentState!.popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();
    expect(branch(tester), 0);
  }, variant: macOS);

  group('表单有没保存的修改，先问「放弃修改？」', () {
    Future<void> openForm(WidgetTester tester) => cover(
      tester,
      Builder(
        builder: (context) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final leave = await showConfirmSheet(context, title: '放弃修改？', confirmLabel: '放弃', destructive: true);
            if (leave && context.mounted) Navigator.of(context).pop();
          },
          child: const Scaffold(body: Text('没保存的表单')),
        ),
      ),
    );

    testWidgets('选「放弃」：表单关掉，接着切到设置页，不用再按一次', (tester) async {
      final rig = ShellRig();
      addTearDown(rig.dispose);
      await rig.pump(tester, width: 1000);
      await openForm(tester);
      desktopSettingsRequest.value++;
      await tester.pumpAndSettle();
      expect(find.text('放弃修改？'), findsOneWidget);
      expect(branch(tester), 0, reason: '还没回答，不切页');
      await tester.tap(find.byKey(const ValueKey('confirm-ok')));
      await tester.pumpAndSettle();
      expect(find.text('没保存的表单'), findsNothing);
      expect(branch(tester), 4);
    }, variant: macOS);

    testWidgets('选「继续编辑」：留在表单，这次请求作废，以后正常关掉表单不会跳到设置页', (tester) async {
      final rig = ShellRig();
      addTearDown(rig.dispose);
      await rig.pump(tester, width: 1000);
      await openForm(tester);
      desktopSettingsRequest.value++;
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('没保存的表单'), findsOneWidget);
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('没保存的表单'), findsNothing);
      expect(branch(tester), 0);
    }, variant: macOS);
  });

  testWidgets('托盘的「选节点」：同一套规则，关掉上面的页，切到节点页', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1000);
    await cover(tester, const Scaffold(body: Text('二级页')));
    desktopProxiesRequest.value++;
    await tester.pumpAndSettle();
    expect(find.text('二级页'), findsNothing);
    expect(branch(tester), 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}

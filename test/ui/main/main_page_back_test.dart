import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/floating_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import 'shell_rig.dart';

/// 触控平台的主框架：系统返回键。不在主页时先回主页；在主页时交给系统（退出到桌面）。
/// 竖屏的手机走底部栏的框架；横屏的手机和平板（宽 ≥ 720）走带侧栏的框架，两个一样。
void main() {
  setUp(SettingsStorage.mockInit);

  /// 宽 400：竖屏的手机，底部栏；宽 915：横屏的手机，侧栏。
  final frames = {400.0: '底部栏', 915.0: '侧栏'};

  int currentTab(WidgetTester tester) {
    final bar = find.byType(FloatingBar);
    if (bar.evaluate().isNotEmpty) return tester.widget<FloatingBar>(bar).index;
    return tester.widget<DesktopSidebar>(find.byType(DesktopSidebar)).index;
  }

  Future<void> goTab(WidgetTester tester, int index) async {
    final bar = find.byType(FloatingBar);
    if (bar.evaluate().isNotEmpty) {
      tester.widget<FloatingBar>(bar).onDestination(index);
    } else {
      tester.widget<DesktopSidebar>(find.byType(DesktopSidebar)).onDestination(index);
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// 框架告诉系统的「返回键由 App 自己处理」（预测性返回据此决定是否把返回交给 App）。
  List<bool> captureFrameworkHandlesBack(WidgetTester tester) {
    final calls = <bool>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.setFrameworkHandlesBack') calls.add(call.arguments as bool);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    return calls;
  }

  for (final MapEntry(key: width, value: frame) in frames.entries) {
    testWidgets('$frame（宽 ${width.toInt()}）：在「订阅」页按返回键：回到主页，不退出', (tester) async {
      final rig = ShellRig();
      addTearDown(rig.dispose);
      await rig.pump(tester, width: width);
      await goTab(tester, 2);
      expect(currentTab(tester), 2);

      final handled = await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(handled, isTrue, reason: '返回键由 App 处理，不交给系统退出');
      expect(currentTab(tester), 0);
    });

    testWidgets('$frame（宽 ${width.toInt()}）：在主页按返回键：交给系统（退出到桌面），不拦', (tester) async {
      final rig = ShellRig();
      addTearDown(rig.dispose);
      await rig.pump(tester, width: width);
      expect(currentTab(tester), 0);

      final handled = await tester.binding.handlePopRoute();
      await tester.pump();

      expect(handled, isFalse);
    });

    testWidgets('$frame（宽 ${width.toInt()}）：预测性返回：不在主页时告诉系统返回键由 App 处理；回到主页后交还系统', (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final calls = captureFrameworkHandlesBack(tester);
      final rig = ShellRig();
      addTearDown(rig.dispose);
      await rig.pump(tester, width: width);

      await goTab(tester, 1);
      expect(calls, isNotEmpty);
      expect(calls.last, isTrue, reason: '在「节点」页时返回键要交给 App，系统不能直接退出');

      await goTab(tester, 0);
      expect(calls.last, isFalse, reason: '在主页时交还系统');
    });
  }

  for (final MapEntry(key: width, value: frame) in frames.entries) {
    testWidgets('$frame（宽 ${width.toInt()}）：「订阅」页上面另开了一页时按返回键：先关上那一页，留在「订阅」页', (tester) async {
      final rig = ShellRig();
      addTearDown(rig.dispose);
      await rig.pump(tester, width: width);
      await goTab(tester, 2);

      final shell = find.byType(width < 720 ? FloatingBar : DesktopSidebar);
      Navigator.of(tester.element(shell), rootNavigator: true).push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('pushed-page'))),
      );
      await tester.pumpAndSettle();
      expect(find.text('pushed-page'), findsOneWidget);

      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(handled, isTrue);
      expect(find.text('pushed-page'), findsNothing, reason: '返回键先关上面那一页');
      expect(currentTab(tester), 2, reason: '关上那一页以后还在「订阅」页，不跳回主页');
    });
  }

  testWidgets('侧栏（宽 915）：在日志页按返回键：回到主页，不退出', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    // 日志页要的内核和连接状态
    sl.registerSingleton<FlutterSingBox>(NoopFlutterSingBox());
    sl.registerSingleton<VpnBloc>(rig.vpn);
    addTearDown(sl.reset);
    await rig.pump(tester, width: 915);
    tester.widget<DesktopSidebar>(find.byType(DesktopSidebar)).onLogs!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<DesktopSidebar>(find.byType(DesktopSidebar)).logsSelected, isTrue);

    final handled = await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(handled, isTrue, reason: '日志页不是主页：返回键由 App 处理');
    final sidebar = tester.widget<DesktopSidebar>(find.byType(DesktopSidebar));
    expect(sidebar.logsSelected, isFalse);
    expect(sidebar.index, 0);
  });

  for (final width in frames.keys) {
    testWidgets('桌面平台（Windows，宽 ${width.toInt()}）：不在主页时也不拦返回，和原来一样', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final rig = ShellRig();
        addTearDown(rig.dispose);
        await rig.pump(tester, width: width);
        await goTab(tester, 2);
        expect(currentTab(tester), 2);

        final handled = await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(handled, isFalse);
        expect(currentTab(tester), 2);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}

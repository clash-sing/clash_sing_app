import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/desktop/split_tunneling_page_desktop.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/mobile/split_tunneling_page_mobile.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/split_tunneling_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const channel = MethodChannel(appMethodChannel);

  setUp(() {
    CsSettingsStorage.mockInit();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getLauncherApps') {
        return [
          {'appName': '应用A', 'packageName': 'com.example.a', 'firstInstallTime': 1, 'isSystemApp': false},
        ];
      }
      return null;
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> openWide(WidgetTester tester, TargetPlatform platform) async {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    // 宽度不低于宽屏断点：平板横屏、桌面窗口
    tester.view.physicalSize = const Size(desktopBreakpoint + 280, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: const SplitTunnelingPage(),
      ),
    );
    await tester.pumpAndSettle();
  }

  // 宽屏的分应用代理页只是占位，没有功能；分应用代理只在 Android 上有，宽屏的 Android（平板横屏）
  // 也要用完整的那一页，不能因为转了个方向就少一个功能
  testWidgets('Android 宽屏（平板横屏）：打开的是完整的分应用代理页，不是占位页，应用列表能选', (tester) async {
    await openWide(tester, TargetPlatform.android);
    expect(find.byType(SplitTunnelingPageMobile), findsOneWidget);
    expect(find.byType(SplitTunnelingPageDesktop), findsNothing);
    expect(find.text('Coming soon...'), findsNothing);

    await tester.tap(find.descendant(of: find.byKey(const ValueKey('split-mode')), matching: find.text('白名单')));
    await tester.pumpAndSettle();
    expect(find.text('还没有选应用：现在所有应用都走代理'), findsOneWidget);
    await tester.tap(find.text('应用A'));
    await tester.pumpAndSettle();
    expect(find.text('还没有选应用：现在所有应用都走代理'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // 保存按钮离底边的距离：下面的系统手势条由 SafeArea 让出，宽屏和竖屏一样留 10
  double gapBelowSave(WidgetTester tester) =>
      tester.view.physicalSize.height / tester.view.devicePixelRatio -
      tester.getBottomLeft(find.byKey(const ValueKey('save-split-tunneling'))).dy;

  testWidgets('Android 宽屏：保存按钮下面的留白和竖屏一样（10）', (tester) async {
    await openWide(tester, TargetPlatform.android);
    expect(gapBelowSave(tester), 10);
  });

  testWidgets('桌面平台宽屏：仍是原来的桌面实现', (tester) async {
    await openWide(tester, TargetPlatform.windows);
    expect(find.byType(SplitTunnelingPageDesktop), findsOneWidget);
    expect(find.byType(SplitTunnelingPageMobile), findsNothing);
  });
}

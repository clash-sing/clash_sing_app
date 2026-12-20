import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 新界面的等比放大和转场只是给手机的：桌面平台不能跟着变。
void main() {
  Future<double> widthSeenAt(WidgetTester tester, Size window) async {
    tester.view.physicalSize = window;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late double seen;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => DesignScale(
          stableDevicePixelRatio: 1,
          child: Builder(
            builder: (context) {
              seen = MediaQuery.sizeOf(context).width;
              return const SizedBox();
            },
          ),
        ),
        home: const SizedBox(),
      ),
    );
    return seen;
  }

  testWidgets('Windows 窗口拖到 400 宽：不放大（页面看到的宽度还是 400）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final seen = await widthSeenAt(tester, const Size(400, 700));
    debugDefaultTargetPlatformOverride = null;
    expect(seen, 400);
  });

  testWidgets('Android 手机 400 宽：按 340 的稿子放大（页面看到的宽度小于 400）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final seen = await widthSeenAt(tester, const Size(400, 800));
    debugDefaultTargetPlatformOverride = null;
    expect(seen, lessThan(400));
  });

  Future<double> textScaleSeenAt(WidgetTester tester, Size window, {double system = 1}) async {
    tester.view.physicalSize = window;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = system;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    late double seen;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => DesignScale(
          stableDevicePixelRatio: 1,
          child: Builder(
            builder: (context) {
              seen = MediaQuery.textScalerOf(context).scale(10) / 10;
              return const SizedBox();
            },
          ),
        ),
        home: const SizedBox(),
      ),
    );
    return seen;
  }

  testWidgets('Windows：桌面上的字整体大一号（1.1 倍）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final seen = await textScaleSeenAt(tester, const Size(1000, 700));
    debugDefaultTargetPlatformOverride = null;
    expect(seen, closeTo(kDesktopTextScale, 1e-9));
    expect(kDesktopTextScale, 1.1);
  });

  testWidgets('macOS：系统里调大了字号，桌面的 1.1 倍乘在系统设置之上', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final seen = await textScaleSeenAt(tester, const Size(1000, 700), system: 1.3);
    debugDefaultTargetPlatformOverride = null;
    expect(seen, closeTo(1.3 * kDesktopTextScale, 1e-9));
  });

  testWidgets('Android：字号照系统设置，不乘桌面的比例（宽屏平板也一样）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final phone = await textScaleSeenAt(tester, const Size(400, 800));
    final tablet = await textScaleSeenAt(tester, const Size(1200, 800));
    debugDefaultTargetPlatformOverride = null;
    expect(phone, 1);
    expect(tablet, 1);
  });

  test('转场：macOS 和 iOS 保持 Cupertino（自定义的表里缺项会退回 Zoom）', () {
    final builders = appTheme(Brightness.light, connected: false).pageTransitionsTheme.builders;
    expect(builders[TargetPlatform.macOS], isA<CupertinoPageTransitionsBuilder>());
    expect(builders[TargetPlatform.iOS], isA<CupertinoPageTransitionsBuilder>());
  });

  group('提示条给手机悬浮栏让的位置', () {
    Future<EdgeInsetsGeometry?> marginAt(WidgetTester tester, Size window) async {
      tester.view.physicalSize = window;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light, connected: false),
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: const Scaffold(body: SizedBox()),
        ),
      );
      SnackBarUtil.show('已保存');
      await tester.pump();
      return tester.widget<SnackBar>(find.byType(SnackBar)).margin;
    }

    testWidgets('宽窗口（桌面布局，没有悬浮栏）：离底边 16，不留 92', (tester) async {
      final margin = await marginAt(tester, const Size(1000, 700));
      expect(margin, const EdgeInsets.fromLTRB(14, 0, 14, 16));
    });

    testWidgets('手机宽度：用主题里给悬浮栏让位的那个值（不另外指定）', (tester) async {
      final margin = await marginAt(tester, const Size(400, 800));
      expect(margin, isNull);
    });

    testWidgets('Windows 窄窗口（仍是带侧栏的桌面框架，没有悬浮栏）：离底边 16，不留 92', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final margin = await marginAt(tester, const Size(600, 700));
        expect(margin, const EdgeInsets.fromLTRB(14, 0, 14, 16));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}

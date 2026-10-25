import 'dart:ui' show Size, TextDirection;

import 'package:clash_sing_app/src/ui/widgets/responsive_layout.dart';
import 'package:flutter/material.dart'
    show Colors, ColoredBox, Directionality, Text, Widget;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/tv_mode_helper.dart';

void main() {
  // 视口 1280x720（TV 尺度）：宽度命中 desktop 断点，验证 tvUI 仍优先
  Future<Widget> pump(WidgetTester tester, {required bool isTv}) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(isTv);
    // 测试不经 MaterialApp，Text 需要 Directionality 祖先，手动包一层
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: ResponsiveLayout(
        mobileUI: ColoredBox(color: Colors.red, child: Text('mobile')),
        desktopUI: ColoredBox(color: Colors.blue, child: Text('desktop')),
        tvUI: ColoredBox(color: Colors.green, child: Text('tv')),
      ),
    );
  }

  testWidgets('isTv=true 时优先返回 tvUI（无视宽度断点）', (tester) async {
    await tester.pumpWidget(await pump(tester, isTv: true));
    expect(find.text('tv'), findsOneWidget);
    expect(find.text('desktop'), findsNothing);
  });

  testWidgets('isTv=false 时保持原宽度断点行为（宽屏→desktop）', (tester) async {
    await tester.pumpWidget(await pump(tester, isTv: false));
    expect(find.text('desktop'), findsOneWidget);
  });

  testWidgets('isTv=true 且未提供 tvUI 时回退宽度断点', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: ResponsiveLayout(
          mobileUI: ColoredBox(color: Colors.red, child: Text('mobile')),
          desktopUI: ColoredBox(color: Colors.blue, child: Text('desktop')),
        ),
      ),
    );
    expect(find.text('desktop'), findsOneWidget);
  });
}

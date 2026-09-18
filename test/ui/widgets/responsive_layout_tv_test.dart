import 'dart:ui' show Size, TextDirection;

import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/widgets/responsive_layout.dart';
import 'package:flutter/material.dart'
    show Colors, ColoredBox, Directionality, Text, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 视口 1280x720（TV 尺度）：宽度命中 desktop 断点，验证 tvUI 仍优先
  Widget pump(WidgetTester tester, {required bool isTv}) {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // 测试不经 MaterialApp，Text 需要 Directionality 祖先，手动包一层
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ProviderScope(
        overrides: [
          isTvProvider.overrideWith((ref) => isTv),
        ],
        child: const ResponsiveLayout(
          mobileUI: ColoredBox(color: Colors.red, child: Text('mobile')),
          desktopUI: ColoredBox(color: Colors.blue, child: Text('desktop')),
          tvUI: ColoredBox(color: Colors.green, child: Text('tv')),
        ),
      ),
    );
  }

  testWidgets('isTv=true 时优先返回 tvUI（无视宽度断点）', (tester) async {
    await tester.pumpWidget(pump(tester, isTv: true));
    expect(find.text('tv'), findsOneWidget);
    expect(find.text('desktop'), findsNothing);
  });

  testWidgets('isTv=false 时保持原宽度断点行为（宽屏→desktop）', (tester) async {
    await tester.pumpWidget(pump(tester, isTv: false));
    expect(find.text('desktop'), findsOneWidget);
  });

  testWidgets('isTv=true 且未提供 tvUI 时回退宽度断点', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ProviderScope(
          overrides: [isTvProvider.overrideWith((ref) => true)],
          child: const ResponsiveLayout(
            mobileUI: ColoredBox(color: Colors.red, child: Text('mobile')),
            desktopUI: ColoredBox(color: Colors.blue, child: Text('desktop')),
          ),
        ),
      ),
    );
    expect(find.text('desktop'), findsOneWidget);
  });
}

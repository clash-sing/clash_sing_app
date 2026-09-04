// 临时验证测试：确认 flutter_svg (vector_graphics) 能正确渲染 logo.svg 中的 <mask> 挖洞
// 背景用品红色，若眼睛区域透出品红则 mask 生效
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';

void main() {
  testWidgets('logo.svg 眼睛 mask 在 flutter_svg 中渲染为透明', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ColoredBox(
          color: const Color(0xFFFF00FF), // 品红，用于辨识透明区域
          child: Center(
            child: SvgPicture.asset(
              'assets/images/logo.svg',
              width: 400,
              height: 400,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(SvgPicture),
      matchesGoldenFile('logo_flutter_golden.png'),
    );
  });
}

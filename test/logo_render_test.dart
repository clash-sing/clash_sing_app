// 确认 flutter_svg (vector_graphics) 能正确渲染 logo.svg：眼睛与斜切是用 evenodd 填充规则
// 挖出来的洞。背景用品红色，眼睛和斜切处透出品红才算渲染正确。
// logo.svg 由 scripts/logo/gen_logo.py 生成；改了形状后用 --update-goldens 更新基准图。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';

void main() {
  testWidgets('logo.svg 的眼睛与斜切在 flutter_svg 中渲染为透明', (tester) async {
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

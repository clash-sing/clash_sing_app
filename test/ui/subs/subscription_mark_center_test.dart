import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/subs/desktop/subscription_table.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 字标里的字落在色块正中：装上 Windows 上真实的两种字体，量画出来的白色在哪里。
void main() {
  setUpAll(() async {
    for (final (family, file, weights) in [
      ('RobotoFlex', 'RobotoFlex', [400, 700]),
      // 主题按跑测试的机器定汉字用哪个字体（macOS 是 PingFang SC，Linux 是 Noto Sans CJK SC）：
      // 几个名字都注册成随包的那一份
      ('CsSansSC', 'CsSansSC', [400, 700]),
      ('PingFang SC', 'CsSansSC', [400, 700]),
      ('Noto Sans CJK SC', 'CsSansSC', [400, 700]),
    ]) {
      final loader = FontLoader(family);
      for (final weight in weights) {
        loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$file-$weight.ttf').readAsBytesSync())));
      }
      await loader.load();
    }
  });

  for (final name in ['旧订阅', '国内', 'Home', 'node', '8 号']) {
    testWidgets('「$name」：字的上下留白相差不到 2', (tester) async {
      const key = ValueKey('mark');
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: Material(
            child: Center(child: RepaintBoundary(key: key, child: SubscriptionMark(id: 2, name: name))),
          ),
        ),
      );
      const scale = 4;
      final data = await tester.runAsync(() async {
        final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(key)).toImage(pixelRatio: scale * 1.0);
        return image.toByteData(format: ui.ImageByteFormat.rawRgba);
      });
      const side = 32 * scale;
      var top = side, bottom = 0;
      // 四个角是圆的，露出的底是透明的：只看中间
      for (var y = 8; y < side - 8; y++) {
        for (var x = 24; x < side - 24; x++) {
          final red = data!.getUint8((y * side + x) * 4);
          if (red > 160) {
            top = math.min(top, y);
            bottom = math.max(bottom, y + 1);
          }
        }
      }
      expect(bottom, greaterThan(top));
      expect((top - (side - bottom)).abs() / scale, lessThan(2), reason: '上 ${top / scale}，下 ${(side - bottom) / scale}');
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }
}

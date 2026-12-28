import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 输入框的灰线落在整个像素上：框的位置、高度不是整数时，上下左右四条线也都是一条实的，不是两条半透明的。
void main() {
  const shot = ValueKey('shot');

  for (final (dpr, top, height) in [
    (1.0, 10.0, 36.0),
    (1.0, 10.5, 35.0),
    (1.0, 10.25, 35.4),
    (1.25, 10.3, 35.4),
    (1.5, 10.5, 36.0),
    (1.75, 10.5, 35.2),
  ]) {
    testWidgets('缩放 $dpr，从 $top 起、高 $height：四条线都是实的', (tester) async {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = Size(200 * dpr, 100 * dpr);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: RepaintBoundary(
            key: shot,
            child: ColoredBox(
              color: const Color(0xFFFFFFFF),
              child: Stack(
                children: [
                  Positioned(
                    left: 20.5,
                    top: top,
                    width: 100,
                    height: height,
                    child: const FieldFrame(radius: BorderRadius.zero, child: SizedBox.expand()),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final want = DesktopLook.fieldLine(AppTone.of(tester.element(find.byType(FieldFrame))));
      final image = await tester.runAsync(
        () => tester.renderObject<RenderRepaintBoundary>(find.byKey(shot)).toImage(pixelRatio: dpr),
      );
      final data = (await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
      int red(int x, int y) => data.getUint8((y * image!.width + x) * 4);
      final line = (want.r * 255).round();
      // 沿一条直线走过去：不是白的像素应该全是那一种灰，每一边各 1 个物理像素宽（缩放不到 2 倍时）
      final w = image!.width, h = image.height;
      final column = [for (var y = 0; y < h; y++) red((70 * dpr).round(), y)].where((v) => v != 255).toList();
      final row = [for (var x = 0; x < w; x++) red(x, (28 * dpr).round())].where((v) => v != 255).toList();
      final thick = dpr.round();
      expect(column, List.filled(thick * 2, line), reason: '上下两条');
      expect(row, List.filled(thick * 2, line), reason: '左右两条');
      image.dispose();
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }
}

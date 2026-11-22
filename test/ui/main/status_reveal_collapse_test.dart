import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clash_sing_app/src/ui/main/destop/desktop_status.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 侧栏底部那一块收起（有内容换成没有）时画出来的样子：旧内容跟着高度收起、同时淡出，
/// 不是第一帧就不见；也不画到这一块的外框上面去。
void main() {
  const shot = ValueKey('shot');
  const red = Color(0xFFFF0000);
  const blue = Color(0xFF0000FF);

  Widget host(Object kind, Widget child) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: RepaintBoundary(
      key: shot,
      child: ColoredBox(
        color: Colors.white,
        child: Align(
          alignment: Alignment.bottomLeft,
          child: SizedBox(width: 200, child: StatusReveal(kind: kind, child: child)),
        ),
      ),
    ),
  );

  Widget block(Color color, double height) => SizedBox(width: 200, height: height, child: ColoredBox(color: color));

  /// 现在画面上 x = 100 这一竖列的颜色，从上到下每个像素一个。
  Future<List<Color>> column(WidgetTester tester) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(shot));
    late ui.Image image;
    late ByteData bytes;
    await tester.runAsync(() async {
      image = await boundary.toImage();
      bytes = (await image.toByteData())!;
    });
    final colors = [
      for (var y = 0; y < image.height; y++)
        () {
          final at = (y * image.width + 100) * 4;
          return Color.fromARGB(bytes.getUint8(at + 3), bytes.getUint8(at), bytes.getUint8(at + 1), bytes.getUint8(at + 2));
        }(),
    ];
    image.dispose();
    return colors;
  }

  bool white(Color c) => c.r > 0.99 && c.g > 0.99 && c.b > 0.99;

  void view(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 300);
    addTearDown(tester.view.reset);
  }

  testWidgets('有内容换成没有：途中旧内容还画着（在收起的外框里面），外框上面什么都不画', (tester) async {
    view(tester);
    await tester.pumpWidget(host('on', block(red, 60)));
    await tester.pumpWidget(host('none', const SizedBox.shrink()));
    await tester.pump(const Duration(milliseconds: 60));
    final frame = tester.getRect(find.byType(StatusReveal));
    expect(frame.height, inExclusiveRange(10, 55));
    final pixels = await column(tester);
    final inside = pixels[(frame.bottom - frame.height / 2).round()];
    expect(white(inside), isFalse, reason: '收起途中旧内容应仍画在外框里（现在是 $inside）');
    for (var y = 0; y < frame.top.floor() - 1; y++) {
      expect(white(pixels[y]), isTrue, reason: '外框（上沿 ${frame.top}）上面不应画出旧内容：y=$y 是 ${pixels[y]}');
    }
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(StatusReveal)).height, 0);
    expect((await column(tester)).every(white), isTrue);
  });

  testWidgets('没有内容换成有：新内容只画在长出来的外框里面', (tester) async {
    view(tester);
    await tester.pumpWidget(host('none', const SizedBox.shrink()));
    await tester.pumpWidget(host('on', block(red, 60)));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 60));
    final frame = tester.getRect(find.byType(StatusReveal));
    expect(frame.height, inExclusiveRange(5, 60));
    final pixels = await column(tester);
    expect(white(pixels[(frame.bottom - 2).round()]), isFalse);
    for (var y = 0; y < frame.top.floor() - 1; y++) {
      expect(white(pixels[y]), isTrue, reason: 'y=$y');
    }
    await tester.pumpAndSettle();
  });

  testWidgets('一种内容换成同样高的另一种：途中两份都画在外框里面，外框上面什么都不画', (tester) async {
    view(tester);
    await tester.pumpWidget(host('on', block(red, 60)));
    await tester.pumpWidget(host('failed', block(blue, 60)));
    await tester.pump(const Duration(milliseconds: 60));
    final frame = tester.getRect(find.byType(StatusReveal));
    expect(frame.height, 60);
    final pixels = await column(tester);
    final inside = pixels[(frame.bottom - 30).round()];
    // 旧的（红）在淡出、新的（蓝）在淡入：两种颜色都有
    expect(white(inside), isFalse);
    expect(inside.g, lessThan(0.9));
    expect(inside.r, greaterThan(0.05));
    expect(inside.b, greaterThan(0.05));
    for (var y = 0; y < frame.top.floor() - 1; y++) {
      expect(white(pixels[y]), isTrue, reason: 'y=$y');
    }
    await tester.pumpAndSettle();
  });
}

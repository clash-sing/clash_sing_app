import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clash_sing_app/src/ui/main/destop/desktop_status.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 侧栏底部那一块出现和收起时画出来的样子：内容只在位置完整的时候看得见，不露出被切了一半的字；
/// 也不画到这一块的外框上面去。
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
          child: SizedBox(width: 200, child: StatusReveal(kind: kind, empty: kind == 'none', child: child)),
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

  testWidgets('有内容换成没有：旧内容先淡出，淡完了高度才收，不会露出被切了一半的字', (tester) async {
    view(tester);
    await tester.pumpWidget(host('on', block(red, 60)));
    await tester.pumpWidget(host('none', const SizedBox.shrink()));
    var fading = 0, shrinking = 0;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      final height = tester.getSize(find.byType(StatusReveal)).height;
      final blank = (await column(tester)).every(white);
      if (height > 59.5) {
        if (!blank) fading++;
        continue;
      }
      if (height > 0) shrinking++;
      expect(blank, isTrue, reason: '高度已经收到 $height，旧内容还看得见');
    }
    expect(fading, greaterThan(5), reason: '旧内容是慢慢淡出的，不是第一帧就不见');
    expect(shrinking, greaterThan(5), reason: '高度是慢慢收的');
    expect(tester.getSize(find.byType(StatusReveal)).height, 0);
  });

  testWidgets('没有内容换成有：先把位置让出来，新内容再淡入，不会露出被切了一半的字', (tester) async {
    view(tester);
    await tester.pumpWidget(host('none', const SizedBox.shrink()));
    await tester.pumpWidget(host('on', block(red, 60)));
    var growing = 0;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      final height = tester.getSize(find.byType(StatusReveal)).height;
      if (height >= 59.5) continue;
      growing++;
      expect((await column(tester)).every(white), isTrue, reason: '高度才 $height，内容已经画出来了');
    }
    expect(growing, greaterThan(5), reason: '高度是慢慢长出来的');
    expect((await column(tester))[270], red);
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

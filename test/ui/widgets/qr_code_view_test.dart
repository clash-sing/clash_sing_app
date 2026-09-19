import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clash_sing_app/src/ui/widgets/qr_code_view.dart';
// RenderRepaintBoundary 需直接引 rendering 层：flutter/widgets.dart 只从中
// show 了 TextSelectionHandleType 一个符号
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

/// QrCodeView 渲染行为测试。
///
/// 断言刻意全部落在**渲染出的像素**上，而非组件内部字段：这个组件唯一的职责
/// 就是让手机相机扫出一个正确的地址，只有像素能证明这件事。字段级断言
/// （比如「data 属性等于传入值」）在组件忘记把 data 喂给绘制逻辑时依然会通过。
void main() {
  const url = 'http://192.168.1.5:8080';

  testWidgets('点阵确由 data 生成：同 data 像素一致，换 data 像素必变', (tester) async {
    final first = await _render(tester, url, 240);
    final again = await _render(tester, url, 240);
    final other = await _render(tester, 'http://192.168.1.6:8080', 240);

    expect(first, equals(again), reason: '同一 data 两次渲染应逐像素一致');
    expect(
      first,
      isNot(equals(other)),
      reason: 'data 变了点阵必须跟着变，否则手机扫出来是另一个地址（静默失效）',
    );
  });

  testWidgets('输出为 size 见方的正方形', (tester) async {
    await _pump(tester, url, 200);
    expect(tester.getSize(find.byType(QrCodeView)), const Size(200, 200));
  });

  testWidgets('白底 + 四周静默区 + 中心有黑模块（深色主题下也必须可扫）', (tester) async {
    const size = 240.0;
    final pixels = await _render(tester, url, size);
    final w = size.toInt();

    // 四角必须是纯白不透明白：这就是静默区。深色主题下若让底色透出来，
    // 相机无法把码从背景里切出来，直接扫不出。
    for (final (x, y) in [(1, 1), (w - 2, 1), (1, w - 2), (w - 2, w - 2)]) {
      expect(_isWhite(pixels, w, x, y), isTrue, reason: '($x,$y) 应落在白色静默区内');
    }
    // 中心区必须有黑模块，否则可能只是一整块白底没画码
    expect(_darkCount(pixels, w), greaterThan(0), reason: '中心区应画出黑色模块');
  });

  testWidgets('画出的点阵与 qr 包对该 data 的输出逐模块一致', (tester) async {
    const size = 240.0;
    final pixels = await _render(tester, url, size);
    final w = size.toInt();

    // 几何全部从渲染结果自身测出，不复用实现里的 origin/边长公式，
    // 否则实现算错时测试会跟着一起错
    final bounds = _darkBounds(pixels, w);
    final expected = QrImage(QrCode(
      payload: QrPayload.fromString(url),
      errorCorrectLevel: QrErrorCorrectLevel.medium,
    ));
    final module = (bounds.right - bounds.left + 1) / expected.moduleCount;

    // 逐模块比对：模块错位、行列转置、镜像翻转都会在这里暴露
    final mismatched = <String>[];
    for (var row = 0; row < expected.moduleCount; row++) {
      for (var col = 0; col < expected.moduleCount; col++) {
        final x = (bounds.left + (col + 0.5) * module).floor();
        final y = (bounds.top + (row + 0.5) * module).floor();
        final painted = !_isWhite(pixels, w, x, y);
        if (painted != expected.isDark(row, col)) {
          mismatched.add('($row,$col) 画=${painted ? "深" : "浅"}');
        }
      }
    }
    expect(mismatched, isEmpty, reason: '共 ${mismatched.length} 个模块画错');
  });

  testWidgets('退化尺寸（布局算得 0 或极小）不抛异常', (tester) async {
    for (final size in [0.0, 1.0, 3.7, 20.5]) {
      await _pump(tester, url, size);
      expect(tester.takeException(), isNull, reason: 'size=$size 不应抛异常');
    }
  });
}

/// 渲染并返回原始 RGBA 像素（pixelRatio 固定 1:1，便于按逻辑像素对位取点）
Future<Uint8List> _render(WidgetTester tester, String data, double size) async {
  final key = await _pump(tester, data, size);
  late Uint8List raw;
  // toImage 需要真实异步间隙，必须走 runAsync
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    raw = bytes!.buffer.asUint8List();
  });
  return raw;
}

Future<GlobalKey> _pump(WidgetTester tester, String data, double size) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    MaterialApp(
      home: Center(
        child: RepaintBoundary(key: key, child: QrCodeView(data: data, size: size)),
      ),
    ),
  );
  return key;
}

/// 该点是否为不透明白色
bool _isWhite(Uint8List rgba, int width, int x, int y) {
  final i = (y * width + x) * 4;
  return rgba[i] == 255 &&
      rgba[i + 1] == 255 &&
      rgba[i + 2] == 255 &&
      rgba[i + 3] == 255;
}

/// 深色像素的包围盒。三个定位图案（左上 / 右上 / 左下）的外圈全为深色，
/// 所以这个包围盒必然正好等于码区矩形——右下角模块即使是浅色也不影响。
Rect _darkBounds(Uint8List rgba, int width) {
  var left = width, top = width, right = -1, bottom = -1;
  for (var y = 0; y < width; y++) {
    for (var x = 0; x < width; x++) {
      if (_isWhite(rgba, width, x, y)) continue;
      if (x < left) left = x;
      if (x > right) right = x;
      if (y < top) top = y;
      if (y > bottom) bottom = y;
    }
  }
  return Rect.fromLTRB(
    left.toDouble(),
    top.toDouble(),
    right.toDouble(),
    bottom.toDouble(),
  );
}

/// 中心三分之一区域内的深色像素数（确认真画了码）
int _darkCount(Uint8List rgba, int width) {
  var count = 0;
  for (var y = width ~/ 3; y < width * 2 ~/ 3; y++) {
    for (var x = width ~/ 3; x < width * 2 ~/ 3; x++) {
      if (rgba[(y * width + x) * 4] < 128) count++;
    }
  }
  return count;
}

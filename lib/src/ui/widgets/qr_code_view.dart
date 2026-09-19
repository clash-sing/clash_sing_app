import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

/// 二维码展示组件：把一段文本渲染成手机相机可扫的二维码。
///
/// 两个刻意的设计决定：
/// - **白底黑模块、不跟随主题**。深色主题下用主题色画码（浅色模块）或简单反色
///   都扫不出来，所以这里固定是一个白色方块，由调用方在版式上把它当卡片处理。
/// - **静默区画在组件内部**（四周各留 4 模块白边），不依赖外部留白，
///   这样组件单独摆在哪都是可扫的。
class QrCodeView extends StatefulWidget {
  const QrCodeView({super.key, required this.data, required this.size});

  /// 要编码的文本（本项目的场景是 http://IP:端口 的导入地址）
  final String data;

  /// 边长（正方形，逻辑像素）
  final double size;

  @override
  State<QrCodeView> createState() => _QrCodeViewState();
}

class _QrCodeViewState extends State<QrCodeView> {
  late _QrPainter _painter = _QrPainter(widget.data);

  @override
  void didUpdateWidget(QrCodeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // data 不变则复用 painter，保住里面缓存的点阵
    if (oldWidget.data != widget.data) _painter = _QrPainter(widget.data);
  }

  @override
  Widget build(BuildContext context) {
    // RepaintBoundary：同页的环形进度条每帧都在重绘，隔离后二维码不跟着重画
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(painter: _painter),
      ),
    );
  }
}

/// 二维码绘制器
class _QrPainter extends CustomPainter {
  _QrPainter(this.data);

  final String data;

  /// 四周静默区宽度（模块数），QR 规范要求至少 4
  static const int _quietZone = 4;

  /// 点阵只在 data 变化时算一次。QR 的掩码优选是 O(8 × 模块数²) 的实算，
  /// 直接放进 paint() 会在每次重绘时重算。
  QrImage? _cached;

  QrImage get _image =>
      _cached ??= QrImage(QrCode(
        payload: QrPayload.fromString(data),
        errorCorrectLevel: QrErrorCorrectLevel.medium,
      ));

  @override
  void paint(Canvas canvas, Size size) {
    // 布局可能算出 0（极端窄窗），此时静默退出而非抛异常
    final side = math.min(size.width, size.height);
    if (side <= 0) return;

    final image = _image;
    final totalModules = image.moduleCount + _quietZone * 2;

    // 每模块取整数边长，保证所有模块等宽——模块宽度不匀才是远距离扫不出的主因。
    // 小到不足 1 逻辑像素时退回小数：宁可略糊，也不要溢出画布。
    final exact = side / totalModules;
    final module = exact >= 1 ? exact.floorToDouble() : exact;

    // 白底铺满整个画布，它同时就是静默区
    canvas.drawRect(
      Rect.fromLTWH(0, 0, side, side),
      Paint()..color = const Color(0xFFFFFFFF),
    );

    // 等宽网格整体居中
    final drawn = module * totalModules;
    final origin = (side - drawn) / 2;

    final dark = Paint()
      ..color = const Color(0xFF000000)
      ..isAntiAlias = false; // 整数格 + 关抗锯齿 = 边缘锐利
    for (var row = 0; row < image.moduleCount; row++) {
      for (var col = 0; col < image.moduleCount; col++) {
        if (!image.isDark(row, col)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            origin + (col + _quietZone) * module,
            origin + (row + _quietZone) * module,
            module,
            module,
          ),
          dark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) => oldDelegate.data != data;
}

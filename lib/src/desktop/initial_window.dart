import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;

/// 窗口能拖到的最小尺寸。再窄，去掉图标侧栏（72）以后主页那一排——出站模式、出口 IP——写不全。
const minimumWindowSize = Size(520, 600);

/// 窗口在可用区域是 [available] 的屏幕上能拖到的最小尺寸：可用高度比 [minimumWindowSize] 还矮的屏幕
/// （1366×768、缩放 125% 时只有 566）上用可用高度，不然窗口底边一直落在任务栏后面。
/// 矮的时候各页自己滚动。取不到可用区域时用 [minimumWindowSize]。
Size minimumWindowSizeFor(Size? available) => available == null || available.isEmpty
    ? minimumWindowSize
    : Size(minimumWindowSize.width, math.min(minimumWindowSize.height, available.height));

/// 第一次显示窗口时用的尺寸：默认尺寸 [preferred] 放进屏幕的可用区域 [available]
/// （屏幕去掉任务栏、程序坞之后的部分，逻辑像素）。
///
/// 小屏幕或缩放比例大时可用区域比默认尺寸小，照默认尺寸开窗口，底边会落到任务栏后面，
/// 窗口最下面的连接开关就看不到。可用区域比最小尺寸 [minimum] 还小时仍用最小尺寸：
/// 界面在更小的窗口里排不下。取不到可用区域时用默认尺寸。
Size fitInitialWindowSize({required Size preferred, required Size minimum, Size? available}) {
  if (available == null || available.isEmpty) return preferred;
  return Size(
    math.max(minimum.width, math.min(preferred.width, available.width)),
    math.max(minimum.height, math.min(preferred.height, available.height)),
  );
}

/// 第一次显示窗口时窗口左上角的位置：尺寸为 [size] 的窗口放在可用区域的正中。
/// [origin] 是可用区域的左上角，[available] 是可用区域的尺寸（和算尺寸时是同一块屏幕）。
///
/// 某个方向上窗口比可用区域大时，这个方向对齐可用区域的起点，多出来的部分留在下边、右边：
/// 标题栏在窗口顶部，顶边落到屏幕外就点不到关闭键和拖动区。
Offset initialWindowPosition({required Size size, required Offset origin, required Size available}) {
  return Offset(
    origin.dx + math.max(0.0, (available.width - size.width) / 2),
    origin.dy + math.max(0.0, (available.height - size.height) / 2),
  );
}

/// 上次关掉时窗口的位置和尺寸 [saved]（逻辑像素）还能不能照着用。[displays] 是现在每块屏幕的
/// 可用区域。
///
/// 换了显示器、拔掉了第二块屏幕以后，上次的位置可能落在所有屏幕外面：窗口开出来看不见。
/// 所以标题栏那一条（窗口最上面 40 像素）要有至少 100 像素宽露在某一块屏幕里，拖得回来，
/// 才照着用；否则返回 null，按第一次打开的规则开。没存过、存的比最小尺寸 [minimum] 还小的
/// 也返回 null。换到更小的屏幕以后，标题栏还在屏幕上，但上次的尺寸比那块屏幕的可用区域大：
/// 窗口下面伸到屏幕外，也返回 null（Windows 上只大出看不见的边框的不算）。
///
/// [savedScale] 是存的时候窗口的缩放，[scale] 是启动窗口现在的缩放。Windows 上逻辑像素按窗口
/// 当时的缩放换算成物理像素：两块屏缩放不同时，存在副屏上的逻辑坐标按主屏的缩放换回去，物理位置
/// 和上次的不一样，可能落在所有屏幕外面。所以 Windows 上两者不同（或没存过缩放）时也返回 null。
/// macOS 的窗口坐标是点，和屏幕的缩放无关，不比较缩放。
Rect? restoredWindowBounds({
  required Rect? saved,
  required double? savedScale,
  required double scale,
  required List<Rect> displays,
  required Size minimum,
}) {
  if (saved == null || saved.width < minimum.width || saved.height < minimum.height) return null;
  if (defaultTargetPlatform == TargetPlatform.windows && savedScale != scale) return null;
  final titleBar = Rect.fromLTWH(saved.left, saved.top, saved.width, 40);
  for (final d in displays) {
    final shown = titleBar.intersect(d);
    // Windows 上尺寸留一点余量：窗口的范围包含左右和下边看不见的边框（各约 7 像素），贴边后的窗口比可用区域
    // 大一点。宽高用同一个整数值 16，高度方向因此多放过几个像素
    final slack = defaultTargetPlatform == TargetPlatform.windows ? 16.0 : 0.0;
    if (shown.width >= 100 &&
        shown.height >= 20 &&
        saved.width <= d.width + slack &&
        saved.height <= d.height + slack) {
      return saved;
    }
  }
  return null;
}

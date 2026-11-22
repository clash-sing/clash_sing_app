import 'dart:math' as math;
import 'dart:ui';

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

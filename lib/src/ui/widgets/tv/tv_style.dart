import 'dart:ui' show Size;

/// TV（隔着三米、用遥控器）的尺寸和焦点规则。
///
/// 颜色不在这里：TV 和手机共用同一套色调（`AppTone`），连上以后整套界面一起换成品牌蓝。
/// 这里只放 TV 自己的东西：画布多大、字多大、焦点怎么画。
///
/// 焦点和选中各用一种表示，互不借用：
/// - **底色说状态**：深蓝底（`tone.sel`）只表示「选中、正在用的那一个」，和手机一样。
/// - **外框说焦点**：焦点在哪一项，那一项外面隔开一圈页面底色，再画一圈正文色（`tone.ink`）的框，
///   并且整块放大一点。框画在块的外面，所以不管块本身是面板色还是深蓝，框都和页面底色对比，
///   深蓝的选中项拿到焦点时也一眼看得出。
abstract final class TvStyle {
  /// 设计画布的宽度。界面按这个宽度排，再整体放大到屏幕上（见 `TvScale`）：
  /// 1080p 的电视不管系统报的像素比是 1、1.5 还是 2，看到的都是同一个大小。
  static const double canvasWidth = 960;

  /// 焦点框的线宽，和它离块边缘隔开的距离。
  static const double focusRingWidth = 3;
  static const double focusRingGap = 3;

  /// 拿到焦点时每边放大多少（按块的宽度换算成比例，宽的行和窄的格子放大的距离一样）。
  static const double focusLift = 4;

  /// 焦点框一共伸出块外多远。挨着的两块之间、块和滚动区边缘之间至少留这么多，
  /// 框才不会被邻居盖住或被滚动区裁掉。
  static const double focusReach = focusLift + focusRingGap + focusRingWidth;

  /// 左右挨着的块之间的缝：比 [focusReach] 宽，拿到焦点的那一块的框不压到邻居。
  ///
  /// 上下挨着的块不用另加缝：每一块（`TvCard`）上下自带 [focusReach] 的留白，
  /// 两块之间就是 2 × [focusReach]。留白算在能拿焦点的那一块里面，所以列表滚动、把拿到焦点的
  /// 那一块滚进来时，连外面的焦点框一起滚进来，不会被屏幕边或滚动区的边裁掉。
  static const double gap = 12;

  /// 页面内容离屏幕边的距离（电视的安全区：边缘可能被裁掉）。
  static const double pageX = 40;
  static const double pageTop = 24;
  static const double pageBottom = 32;

  /// 圆角：一行高的东西是胶囊（圆角取高的一半），多行的块用这个圆角。
  static const double radius = 20;

  /// 最小可命中高度。
  static const double hitExtent = 56.0;

  /// 页头（标题和页头的按钮）那一行的高度。
  static const double headerHeight = 88;

  /// 页头里带文字的胶囊按钮的高度。
  static const double chipHeight = 48;

  // 字号（设计画布上的大小）。手机的字阶到 16 为止；电视隔得远，整体大一档。
  /// 说明、读数的标签。
  static const double caption = 13;

  /// 组名、次要的一行。
  static const double label = 14;

  /// 正文：节点名、设置项的说明。
  static const double body = 16;

  /// 行标题：设置项、订阅名、选项。
  static const double title = 18;

  /// 页面标题。
  static const double pageTitle = 26;

  /// 主页的连接状态词：这一页最大的字。
  static const double status = 34;

  /// 一块的圆角半径：胶囊取高的一半，别的取 [radius]（不超过高的一半）。
  static double cornerFor(Size size, {required bool capsule}) {
    final half = size.shortestSide / 2;
    return capsule || radius > half ? half : radius;
  }
}

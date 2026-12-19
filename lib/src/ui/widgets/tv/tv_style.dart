import 'dart:ui' show Size;

/// TV（隔着三米、用遥控器）的尺寸和焦点规则。
///
/// 颜色不在这里：TV 和手机共用同一套色调（`AppTone`），连上以后整套界面一起换成品牌蓝。
/// 形状也和手机共用：一组面板拼成一个大圆角矩形（`tileRadius`、`Tiles`）。
/// 这里只放 TV 自己的东西：画布多大、字多大、焦点怎么画。
///
/// 焦点和选中各用一种表示，互不借用：
/// - **底色说状态**：深蓝底（`tone.sel`）只表示「选中、正在用的那一个」，和手机一样。
/// - **描边说焦点**：焦点在哪一块，那一块里面贴着边画一圈描边，形状跟着这一块自己的圆角走；
///   面板色的块描边用正文色，并且底色略深一点；深蓝的块描边用深蓝上的字色，往里收一圈
///   （[focusInsetOnSel]），外面留一道深蓝。
///   描边画在块里面，拼块之间 4 的缝不会被压住；块同时放大一点（[focusGrow]），
///   上下多出来的不超过缝，左右挨着别的块时也不超过缝，拼块的缝不会被挤掉。
abstract final class TvStyle {
  /// 设计画布的宽度。界面按这个宽度排，再整体放大到屏幕上（见 `TvScale`）：
  /// 1080p 的电视不管系统报的像素比是 1、1.5 还是 2，看到的都是同一个大小。
  static const double canvasWidth = 960;

  /// 焦点描边的线宽。
  static const double focusRingWidth = 3;

  /// 深蓝（选中）的块拿到焦点时，描边离块边多远：外面留一道深蓝，浅色的描边才不会
  /// 和块外面浅色的底连成一片（深色界面里反过来，同理）。
  static const double focusInsetOnSel = 4;

  /// 拿到焦点的块放大多少（Android TV 的焦点除了描边也放大；设计指南给的默认值是 1.025、1.05、1.1）。
  /// 宽的块 [focusGrow]，胶囊 [focusGrowCapsule]；再按块的大小收，每边多出来的不超过
  /// [focusGrowRoomX] / [focusGrowRoomY]，不压到旁边的块。放大只在画的时候，布局不变。
  static const double focusGrow = 1.03;
  static const double focusGrowCapsule = 1.1;

  /// 放大时上下每边最多多出多少：拼块之间的缝（`Tiles.gap`）。胶囊左右也用它（胶囊常常并排）。
  static const double focusGrowRoomY = 4;

  /// 放大时单独的块左右每边最多多出多少（左右没有挨着的块；滚动的列表两边要留出这么多，放大时不被切掉）。
  static const double focusGrowRoomX = 8;

  /// 电源键（单独的一个圆，不在拼块里）的焦点框画在外面：离边缘隔开的距离、放大多少。
  static const double focusRingGap = 3;
  static const double focusLift = 4;

  /// 电源键的焦点框一共伸出圆外多远。
  static const double focusReach = focusLift + focusRingGap + focusRingWidth;

  /// 两组拼块之间、页面上不同区域之间的距离。
  static const double gap = 16;

  /// 页面内容离屏幕边的距离（电视的安全区：边缘可能被裁掉）。取画布的 5%：左右 48、上下 27
  /// （Android TV 设计指南 Layouts 一节「Ensure visibility and overscan safety」）。
  /// 滚动的列表照旧滚到屏幕底边，下边距是列表里面的留白：屏幕外的东西露出一部分是「下面还有」。
  static const double pageX = 48;
  static const double pageTop = 27;
  static const double pageBottom = 27;

  /// 不在拼块里的单独一块的圆角（拼块的圆角见 `tileRadius`）；一行高的按钮是胶囊。
  static const double radius = 28;

  /// 列表里一行（行式条目）的最小高度。
  static const double hitExtent = 56.0;

  /// 页头（标题和页头的按钮）那一行的高度。
  static const double headerHeight = 88;

  /// 带文字的胶囊按钮的高度（Compose for TV 的按钮最矮 40）。
  static const double chipHeight = 48;

  /// 行内选值那一行的高度：胶囊上下各留 6。设置页的开关行也取这个高度，同一页的行一样高。
  static const double optionRowExtent = chipHeight + 12;

  // 字号（设计画布上的大小）。手机的字阶到 16 为止；电视隔得远，整体大一档。
  /// 说明、读数的标签。
  static const double caption = 13;

  /// 订阅的两格读数（`SubscriptionReadout`）在电视上整体放大的倍数：
  /// 它最小的字（说明）在手机上是 11，放大到 [caption]。
  static const double readoutScale = caption / 11;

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

  /// 主屏左上角的标志和应用名。名字比子页的页标题（[pageTitle]）小一档，不抢状态词。
  static const double brandLogo = 36;
  static const double brandName = 24;

  /// 还没有订阅时主屏上的大号标志。
  static const double emptyLogo = 112;

  /// 单独一块的圆角半径：胶囊取高的一半，别的取 [radius]（不超过高的一半）。
  static double cornerFor(Size size, {required bool capsule}) {
    final half = size.shortestSide / 2;
    return capsule || radius > half ? half : radius;
  }
}

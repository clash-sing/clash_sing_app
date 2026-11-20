import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// 现在是不是桌面平台（Windows、macOS、Linux）。
///
/// 键盘快捷键、鼠标右键菜单、节点搜索这些桌面上的能力跟着平台走，不跟着窗口宽度走：
/// 把窗口拖窄以后人还是坐在键盘和鼠标前面。
bool get isDesktopPlatform =>
    !kIsWeb &&
    switch (defaultTargetPlatform) {
      TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.linux => true,
      _ => false,
    };

/// 一个按手指定的高度（可点的行、块、按钮），在鼠标操作的平台上是多少：矮 12（48 → 36、
/// 52 → 40），最矮 28。触控的平台原样返回。
double pointerExtent(double touch) =>
    // 本来就不到 28 的不再收（也不能拿它当下限去夹，会报错）
    !isDesktopPlatform || touch <= 28 ? touch : (touch - 12 < 28 ? 28 : touch - 12);

/// 鼠标操作的平台上的尺寸。
///
/// 手机和平板用手指点：可点的高度不小于 48，每一项有自己的底色，手指看得见落点。
/// 鼠标指得准，移上去有反馈：行可以矮，没选中的项平时不用底色。风格（颜色、字体、
/// 深蓝表示选中）不变，只换尺寸和「什么时候画底色」。
abstract final class PointerDensity {
  /// 导航项、列表行的高度。
  static const double row = 36;

  /// 多列视图里一格的高度。
  static const double cell = 34;

  /// 工具栏里的控件（搜索框、胶囊）的高度。
  static const double control = 32;

  /// 行与行之间的空隙。
  static const double gap = 2;

  /// 行和块的圆角。一组行不再是连成一片的拼块，每一行自己四个角一样。
  ///
  /// 取行高的一半：一行高的东西（导航项、节点行、出站模式的格子）正好是胶囊，和代理组标签、
  /// 搜索框、按钮、电源键那一条是同一种形状。整个窗口只有这一种圆。
  static const BorderRadius radius = BorderRadius.all(Radius.circular(row / 2));
}

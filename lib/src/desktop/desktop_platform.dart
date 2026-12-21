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

/// 对话框里主动作排在「取消」的前面还是后面，按平台的习惯：Windows 是主动作在前、取消在最后；
/// macOS 和 Linux 是取消在前、主动作在最后。
bool get primaryActionFirst => defaultTargetPlatform == TargetPlatform.windows;

/// 对话框底部的一排按钮，按「取消在前、主动作在后」写好传进来；Windows 上倒过来排。
List<T> dialogActions<T>(List<T> actions) => primaryActionFirst ? actions.reversed.toList() : actions;

/// 一个按手指定的高度（可点的行、块、按钮），在鼠标操作的平台上是多少（见
/// [PointerMetrics.extent]）。触控的平台原样返回。
double pointerExtent(double touch) => isDesktopPlatform ? PointerMetrics.current.extent(touch) : touch;

/// 鼠标操作的平台上的一组尺寸。每个平台一组：Windows、macOS、Linux 各自的列表和控件
/// 习惯的高度不一样，数字跟着平台走；别的尺寸都从这几个数算出来，所以换一组数，形状
/// （能按的是胶囊，列表行和输入框是小圆角）不变。
@immutable
class PointerMetrics {
  const PointerMetrics({required this.row, required this.cell, required this.control, required this.gap});

  /// 导航项、列表行的高度。
  final double row;

  /// 多列视图里一格的高度：名字一行，下面类型一行。
  final double cell;

  /// 工具栏里的控件（搜索框、胶囊）的高度。
  final double control;

  /// 行与行之间的空隙。
  final double gap;

  /// 导航项、分段选择的格子的圆角：行高的一半，正好是胶囊，和按钮、标签是同一种形状。
  BorderRadius get radius => BorderRadius.all(Radius.circular(row / 2));

  /// 列表行和输入框的圆角。表格式的列表里一行不是一颗按钮：用小圆角，一列行排下来是一张表，
  /// 不是一排胶囊。胶囊留给能按的东西（按钮、导航项、标签）。
  BorderRadius get rowRadius => const BorderRadius.all(Radius.circular(8));

  /// 一个按手指定的高度在这里是多少。手指的标准是 48，这里的行高是 [row]：都矮「48 减行高」，
  /// 最矮 28；本来就不到 28 的不动。
  double extent(double touch) {
    if (touch <= 28) return touch;
    final v = touch - (48 - row);
    return v < 28 ? 28 : v;
  }

  // 三个平台现在取同样的数。分开写：以后哪个平台要调，只动它自己那一组
  static const windows = PointerMetrics(row: 36, cell: 50, control: 32, gap: 2);
  static const macOS = PointerMetrics(row: 36, cell: 50, control: 32, gap: 2);
  static const linux = PointerMetrics(row: 36, cell: 50, control: 32, gap: 2);

  /// [platform] 用哪一组。不是鼠标操作的平台也给一组（Windows 的），调用方先判断平台。
  static PointerMetrics of(TargetPlatform platform) => switch (platform) {
    TargetPlatform.macOS => macOS,
    TargetPlatform.linux => linux,
    _ => windows,
  };

  /// 现在这个平台的那一组。
  static PointerMetrics get current => of(defaultTargetPlatform);
}

/// 鼠标操作的平台上的尺寸（现在这个平台的那一组，见 [PointerMetrics]）。
///
/// 手机和平板用手指点：可点的高度不小于 48，每一项有自己的底色，手指看得见落点。
/// 鼠标指得准，移上去有反馈：行可以矮，没选中的项平时不用底色。风格（颜色、字体、
/// 深蓝表示选中）不变，只换尺寸和「什么时候画底色」。
abstract final class PointerDensity {
  static double get row => PointerMetrics.current.row;
  static double get cell => PointerMetrics.current.cell;
  static double get control => PointerMetrics.current.control;
  static double get gap => PointerMetrics.current.gap;
  static BorderRadius get radius => PointerMetrics.current.radius;
  static BorderRadius get rowRadius => PointerMetrics.current.rowRadius;
}

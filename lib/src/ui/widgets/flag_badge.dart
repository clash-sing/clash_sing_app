import 'package:clash_sing_app/src/ui/widgets/flag_image_codes.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// 单独画的一面国旗（节点名开头拆出来的那一面），等同于 `Text(flag, style: TextStyle(fontSize:, height:))`。
///
/// Windows 上 emoji 字体（assets/fonts/NotoColorEmoji.ttf）里的旗是 109 px 一档的位图，
/// 走 DirectWrite 路径缩到字号时按最近邻取样，边缘出锯齿。所以 Windows 上改画随包的图
/// （assets/flags/，从同一份字体里取出的同一张位图）：图片解码时带 mipmap，按 [FilterQuality.medium] 缩小。
/// macOS 上也画这份图：系统字体里的旗同样字号下只有它的四分之三大，两个平台看起来不一样。
///
/// - 占位在 Windows 上仍由原来的那段字排出来（只是不画），宽高和原来一模一样，换了不挪动别的东西；
///   macOS 上那段字比图窄，按图的大小占。读屏读的都还是这段字。
/// - 图放在字体位图原来的位置上：按这份字体的度量对齐基线。
/// - 别的平台、没有这面旗的图、图加载失败：照旧画字。
class FlagBadge extends StatelessWidget {
  const FlagBadge(this.flag, {super.key, required this.fontSize, this.height = 1, this.textScaler});

  /// 两个区域指示符组成的一面旗，例如「🇯🇵」。
  final String flag;
  final double fontSize;

  /// 行高倍数，同 [TextStyle.height]。
  final double height;

  /// 同 [Text.textScaler]：不给就跟着系统文字大小。
  final TextScaler? textScaler;

  // Noto Color Emoji 的度量（2048 单位 / em）：ascender 1900、descender 500。
  // 行高按 height 撑开时，多出来的按上下比例分，基线落在行框高度的 1900/2400 处
  static const double _ascentShare = 1900 / 2400;
  // 旗的位图：109 ppem，图 136×128，基线以上 101
  static const double _ppem = 109;
  static const double _bitmapWidth = 136 / _ppem;
  static const double _bitmapHeight = 128 / _ppem;
  static const double _bitmapAboveBaseline = 101 / _ppem;

  /// 旗的位图左右各有 5 像素透明的边：[size] 号字时，旗看得见的左边比这个部件的左边往里多少、旗有多宽。
  static double insetFor(double size) => size * 5 / _ppem;
  static double visibleWidthFor(double size) => size * 126 / _ppem;

  /// 这面旗随包的图；没有图（或者不是一面旗）返回 null。
  static String? assetOf(String flag) {
    const first = 0x1F1E6; // 区域指示符 A
    const last = 0x1F1FF; // 区域指示符 Z
    final runes = flag.runes.toList();
    if (runes.length != 2 || runes.any((r) => r < first || r > last)) return null;
    final code = String.fromCharCodes([for (final r in runes) 0x61 + r - first]);
    return kFlagImageCodes.contains(code) ? 'assets/flags/$code.png' : null;
  }

  @override
  Widget build(BuildContext context) {
    final text = Text(flag, textScaler: textScaler, style: TextStyle(fontSize: fontSize, height: height));
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    final asset = mac || defaultTargetPlatform == TargetPlatform.windows ? assetOf(flag) : null;
    if (asset == null) return text;
    final size = (textScaler ?? MediaQuery.textScalerOf(context)).scale(fontSize);
    final baseline = size * height * _ascentShare;
    return Image.asset(
      asset,
      width: size * _bitmapWidth,
      height: size * _bitmapHeight,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      // 解码出第一帧之前也是这样：占位在，图还没有
      frameBuilder: (context, image, frame, sync) => Stack(
        clipBehavior: Clip.none,
        children: [
          Visibility(
            visible: false,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            maintainSemantics: true,
            child: mac ? SizedBox(width: size * _bitmapWidth, height: size * height, child: text) : text,
          ),
          Positioned(left: 0, top: baseline - size * _bitmapAboveBaseline, child: image),
        ],
      ),
      errorBuilder: (context, error, stack) => text,
    );
  }
}

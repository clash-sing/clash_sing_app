import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

/// 胶囊只有三档。高度、字号、字重跟着档走，不在各页自己定。
/// 写的高度是手机和平板上的；鼠标操作的平台上读数是 [PointerDensity.readout]，另外两档都是
/// 按钮的高度 [PointerDensity.control]（见 [heightOn]）。
enum CapsuleSize {
  /// 读数：一块能点的读数（主页的出口 IP）。高 26，11 号 w600。
  readout(26, AppType.s11, FontWeight.w600, EdgeInsets.symmetric(horizontal: 9), null),

  /// 动作：跟在一行内容后面的动作（重试 / 编辑 / 证书设置、重新连接、全选 / 清空）。
  /// 高 32，13 号 w700。
  action(32, AppType.s13, FontWeight.w700, EdgeInsets.symmetric(horizontal: 14), 1.2),

  /// 标题栏：页面标题那一行右边的动作（节点页的测速）。高 38，13 号 w700。
  header(38, AppType.s13, FontWeight.w700, EdgeInsets.symmetric(horizontal: 14), null);

  const CapsuleSize(this.height, this.fontSize, this.weight, this.padding, this.lineHeight);

  /// 看得见的高度（手机和平板）。可点的高度一律是 48（鼠标操作的平台 36）。
  final double height;
  final double fontSize;
  final FontWeight weight;

  /// 左右的内边距（带图标的在用的地方另给）。
  final EdgeInsets padding;

  /// 文字的行高倍数；不给就用字体自己的。
  final double? lineHeight;

  /// 看得见的那一块在这里多高。[grow]：跟着系统字号长高。
  double heightOn(BuildContext context, {bool grow = true}) {
    if (isDesktopPlatform) {
      final base = this == readout ? PointerDensity.readout : PointerDensity.control;
      return grow ? deskExtent(context, base) : base;
    }
    // 取整：不取整时上下边落在半个像素上，看起来发虚
    return grow ? scaledExtent(context, height).roundToDouble() : height;
  }
}

/// 胶囊：一块圆头的小底色，里面一个词或一个读数，整块能点。
///
/// 看得见的大小按 [size] 分三档，可点的范围一律不小于 48（多出来的是四周透明的部分）。
/// 看得见的高度跟着系统字号放大（动作类 2 倍时是 51），放进高度写死的一行里时用
/// `grow: false` 让它不跟着长。底色是参数：平常是面板色，
/// 「重新连接」这种这一页唯一要人去点的动作用深蓝。
class Capsule extends StatelessWidget {
  const Capsule({
    super.key,
    required this.size,
    required this.color,
    required this.onTap,
    required this.child,
    this.bodyKey,
    this.padding,
    this.minWidth,
    this.maxWidth,
    this.grow = true,
    this.semanticLabel,
    this.tapHint,
    this.autofocus = false,
    this.focusNode,
    this.ghost = true,
    this.focusColor,
    this.customSemanticsActions,
  });

  /// 读屏的自定义操作，交给 [Pressable]。
  final Map<CustomSemanticsAction, VoidCallback>? customSemanticsActions;

  /// 这一屏打开时键盘焦点先落在这里（对话框的默认按钮）。
  final bool autofocus;

  /// 外面要把焦点放过来时给，交给 [Pressable]。
  final FocusNode? focusNode;

  /// 鼠标操作的平台上，面板色的动作平时不画底（见 [build]）。对话框右下角的键传 false：
  /// 那里没有一排色块，有底才看得出是一颗键。
  final bool ghost;

  /// 焦点框的颜色；不给就按底色定。胶囊放在深蓝的块上时传块上的字色。
  final Color? focusColor;

  final CapsuleSize size;

  /// 底色。
  final Color color;

  /// 为空就是不能点（读屏报停用）。
  final VoidCallback? onTap;

  /// 里面的内容：一般是 [CapsuleLabel]，带图标的自己排一个 Row。
  final Widget child;

  /// 看得见的那一块的 key（量大小用）。
  final Key? bodyKey;

  /// 不给就用这一档的左右内边距。
  final EdgeInsetsGeometry? padding;

  /// 看得见的那一块最窄这么多（一排要一样宽的键），内容居中。
  final double? minWidth;

  /// 最宽这么多（内容自己截断）。
  final double? maxWidth;

  /// 系统字号调大时跟着长高（封顶 1.6 倍），不裁字。所在的那一行高度写死、
  /// 字号也另外封了顶的地方传 false。
  final bool grow;

  final String? semanticLabel;
  final String? tapHint;

  @override
  Widget build(BuildContext context) {
    final max = maxWidth;
    Widget body(Color fill) => Pressable(
      scale: 0.96,
      focusRadius: const BorderRadius.all(Radius.circular(999)),
      minTouch: pointerExtent(48),
      semanticLabel: semanticLabel,
      tapHint: tapHint,
      autofocus: autofocus,
      focusNode: focusNode,
      customSemanticsActions: customSemanticsActions,
      // 实心深色的胶囊（深蓝、报警红）：焦点框和底同色就看不见，换成它上面的字色
      focusColor: focusColor ?? (!isDesktopPlatform
          ? null
          : fill == AppTone.of(context).sel
          ? AppTone.of(context).onSel
          : fill == AppTone.of(context).bad
          ? AppTone.of(context).page
          : null),
      // 实心的底和对话框、页面的底色差得远（浅色主题下白框连着白底）：外面再加一圈深蓝
      focusHalo: isDesktopPlatform && (fill == AppTone.of(context).sel || fill == AppTone.of(context).bad)
          ? AppTone.of(context).sel
          : null,
      onTap: onTap,
      child: Container(
        key: bodyKey,
        height: size.heightOn(context, grow: grow),
        constraints: BoxConstraints(minWidth: minWidth ?? 0, maxWidth: max ?? double.infinity),
        padding: padding ?? size.padding,
        decoration: ShapeDecoration(shape: const StadiumBorder(), color: fill),
        // 宽度跟着内容；比 [minWidth] 窄时撑到那么宽，内容居中
        child: Center(widthFactor: 1, child: child),
      ),
    );
    // 鼠标操作的平台：带字的动作（标题栏、行尾那两档）如果用的是面板色，平时不画底，鼠标移上去
    // 才画——一排按钮不再是一排色块。读数那一档（出口地址）照旧有底：它是一块能点的读数
    final ghost = this.ghost && isDesktopPlatform && size != CapsuleSize.readout && color == AppTone.of(context).card;
    if (!ghost) return body(color);
    // 不能点的：一直没有底，鼠标移上去也不画（画了像是能点）
    if (onTap == null) return body(color.withValues(alpha: 0));
    return HoverBuilder(
      builder: (context, hovered) => body(hovered ? DesktopLook.hover(AppTone.of(context)) : color.withValues(alpha: 0)),
    );
  }
}

/// 胶囊里的那个词：字号、字重跟着档走，汉字上提到色块正中。
class CapsuleLabel extends StatelessWidget {
  const CapsuleLabel(this.text, {super.key, required this.size, required this.color, this.maxScale});

  final String text;
  final CapsuleSize size;
  final Color color;

  /// 系统字号最多放大到几倍（胶囊高度写死的地方用）。不给就不限。
  final double? maxScale;

  /// 这一档的文字样式。胶囊里的内容不是一个词（比如出口 IP 加小眼睛）时直接取它。
  static TextStyle styleOf(CapsuleSize size, Color color) =>
      TextStyle(fontSize: size.fontSize, height: size.lineHeight, fontWeight: size.weight, color: color);

  @override
  Widget build(BuildContext context) {
    final max = maxScale;
    return CjkLift(
      text: text,
      fontSize: size.fontSize,
      child: Text(
        text,
        maxLines: 1,
        textScaler: max == null ? null : MediaQuery.textScalerOf(context).clamp(maxScaleFactor: max),
        style: styleOf(size, color),
      ),
    );
  }
}

/// 「名称 值」写成一句（「排序 默认」）：名称淡、常规字重，值用这一句自己的样式，一眼看到的是值。
/// 两者的先后和中间的标点跟着语言走。
TextSpan labeledValueSpan(BuildContext context, String label, String value) {
  final text = S.of(context).labeledValue(label, value);
  final at = text.lastIndexOf(value);
  return TextSpan(
    children: [
      TextSpan(
        text: text.substring(0, at),
        style: TextStyle(fontWeight: FontWeight.w400, color: AppTone.of(context).mut),
      ),
      TextSpan(text: text.substring(at)),
    ],
  );
}

/// 胶囊里的「名称 值」，见 [labeledValueSpan]。
class CapsuleValueLabel extends StatelessWidget {
  const CapsuleValueLabel({super.key, required this.label, required this.value, required this.size});

  final String label;
  final String value;
  final CapsuleSize size;

  @override
  Widget build(BuildContext context) => CjkLift(
    text: '$label$value',
    fontSize: size.fontSize,
    child: Text.rich(
      labeledValueSpan(context, label, value),
      maxLines: 1,
      style: CapsuleLabel.styleOf(size, AppTone.of(context).ink),
    ),
  );
}

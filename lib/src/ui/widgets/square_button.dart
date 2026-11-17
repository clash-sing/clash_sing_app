import 'package:material_ui/material_ui.dart';

class SquareButton extends StatelessWidget {
  const SquareButton({super.key, required this.icon, this.onPressed, this.tooltip});

  final IconData icon;
  final GestureTapCallback? onPressed;

  /// 按钮名称：长按提示与读屏标签。纯图标按钮应当传入。
  final String? tooltip;
  static const radius = 8.0;
  static const double size = 32.0;
  static const double iconSize = 16.0;

  /// 点击区边长。外观仍是 [size]，四周多出的部分只接收点击（Android 下限 48dp）。
  static const double tapTargetSize = 48.0;

  @override
  Widget build(BuildContext context) {
    final Widget visual = Material(
      // tonal 填充（Material 3 的 filled tonal 图标按钮），不再用细描边
      color: onPressed == null
          ? Colors.transparent
          : Theme.of(context).colorScheme.secondaryContainer,
      borderRadius: const BorderRadius.all(Radius.circular(radius)),
      child: InkWell(
        onTap: onPressed,
        customBorder: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(radius)),
        ),
        child: Ink(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.rectangle,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Icon(
            icon,
            size: iconSize,
            color: onPressed == null
                ? Theme.of(context).disabledColor
                : Theme.of(context).colorScheme.onSecondaryContainer,
          ),
        ),
      ),
    );
    return TapTargetPadding(
      tapTargetSize: tapTargetSize,
      tooltip: tooltip,
      onPressed: onPressed,
      child: visual,
    );
  }
}

/// 给小尺寸的图标按钮补足点击区与名称。
///
/// [child] 保持原有外观并居中；四周补到 [tapTargetSize] 的部分把点击转给
/// [onPressed]。[tooltip] 非空时提供长按提示，并作为读屏标签。
class TapTargetPadding extends StatelessWidget {
  const TapTargetPadding({
    super.key,
    required this.tapTargetSize,
    required this.child,
    this.onPressed,
    this.tooltip,
  });

  final double tapTargetSize;
  final Widget child;
  final GestureTapCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    Widget result = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onPressed,
      child: SizedBox(
        width: tapTargetSize,
        height: tapTargetSize,
        child: Center(child: child),
      ),
    );
    result = Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      label: tooltip,
      onTap: onPressed,
      excludeSemantics: true,
      child: result,
    );
    if (tooltip != null) {
      result = Tooltip(message: tooltip, excludeFromSemantics: true, child: result);
    }
    return result;
  }
}

import 'package:clash_sing_app/src/ui/widgets/square_button.dart';
import 'package:material_ui/material_ui.dart';

class CircleButton extends StatelessWidget {
  const CircleButton({super.key, required this.icon, this.onPressed, this.tooltip});

  final IconData icon;
  final GestureTapCallback? onPressed;

  /// 按钮名称：长按提示与读屏标签。纯图标按钮应当传入。
  final String? tooltip;
  static const double size = 32.0;
  static const double iconSize = 16.0;

  @override
  Widget build(BuildContext context) {
    final Widget visual = Material(
      // tonal 填充（Material 3 的 filled tonal 图标按钮），不再用细描边
      color: onPressed == null
          ? Colors.transparent
          : Theme.of(context).colorScheme.secondaryContainer,
      borderRadius: const BorderRadius.all(Radius.circular(size)),
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: Ink(
          width: size,
          height: size,
          decoration: const BoxDecoration(shape: BoxShape.circle),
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
      tapTargetSize: SquareButton.tapTargetSize,
      tooltip: tooltip,
      onPressed: onPressed,
      child: visual,
    );
  }
}

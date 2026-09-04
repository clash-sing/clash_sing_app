import 'package:material_ui/material_ui.dart';

class NormalButton extends StatelessWidget {
  const NormalButton({
    super.key,
    required this.child,
    this.onPressed,
    EdgeInsets? padding,
    double? radius,
  }) : padding = padding ?? const EdgeInsets.all(4.0),
       assert(radius == null || radius >= 0.0),
       radius = radius ?? 8.0;

  final Widget child;
  final GestureTapCallback? onPressed;
  final double radius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: onPressed == null ? Colors.transparent : Theme.of(context).splashColor,
      borderRadius: BorderRadius.all(Radius.circular(radius)),
      child: InkWell(
        onTap: onPressed,
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(radius)),
        ),
        child: Ink(
          decoration: BoxDecoration(
            shape: BoxShape.rectangle,
            borderRadius: BorderRadius.all(Radius.circular(radius)),
            border: Border.all(
              color: onPressed == null
                  ? Theme.of(context).disabledColor
                  : Theme.of(context).colorScheme.onSurface,
              width: 0.6,
            ),
          ),
          child: Padding(
            padding: padding,
            child: IconTheme.merge(
              data: IconThemeData(
                color: onPressed == null ? Theme.of(context).disabledColor : null,
              ),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: onPressed == null ? Theme.of(context).disabledColor : null),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

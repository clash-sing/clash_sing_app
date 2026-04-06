import 'package:flutter/material.dart';

class CircleButton extends StatelessWidget {
  const CircleButton({super.key, required this.icon, this.onPressed});

  final IconData icon;
  final GestureTapCallback? onPressed;
  static const double size = 32.0;
  static const double iconSize = 16.0;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: Ink(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: onPressed == null
                  ? Theme.of(context).disabledColor
                  : Theme.of(context).colorScheme.onSurface,
              width: 1.0,
            ),
          ),
          child: Icon(
            icon,
            size: iconSize,
            color: onPressed == null ? Theme.of(context).disabledColor : null,
          ),
        ),
      ),
    );
  }
}

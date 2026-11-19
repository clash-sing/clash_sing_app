import 'package:material_ui/material_ui.dart';

/// 放不下就整体缩小，但缩多少按 [widest]（内容最宽的写法）定，不按当前内容定。
///
/// 每秒都在变的读数（网速）用它：直接用 `FittedBox` 的话，数字一变长字就缩小，变短又放大，
/// 看起来忽大忽小。[widest] 不画出来，只占位置；[child] 靠右。
class SteadyFit extends StatelessWidget {
  const SteadyFit({super.key, required this.widest, required this.child});

  final Widget widest;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          ExcludeSemantics(
            child: Visibility(
              visible: false,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: widest,
            ),
          ),
          child,
        ],
      ),
    );
  }
}

import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:material_ui/material_ui.dart';

/// 一小块内容换成另一份时的最小过渡：原位先淡出再淡入，不移动，两份不叠在一起；两份高度不同时高度平滑地变。
///
/// 用在「人在别处做了一个动作，这里的字跟着变」的地方（在列表里换了节点，上面状态带里的
/// 节点名跟着换）：字直接跳变，人不一定注意到它变了；淡一下就够，不需要更大的动作。
/// [id] 相等时只是普通的重建，不做过渡。系统关了动画时直接换。
class ContentSwap extends StatelessWidget {
  const ContentSwap({super.key, required this.id, required this.child});

  final Object id;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    // 退场的那一份要照它原来的宽度排（见下），所以先量这一块最宽能有多宽
    return LayoutBuilder(
      builder: (context, box) => ClipRect(
        // 过渡里只有高度要收着；左右不切，不然换成长一点的字时，右边那一截一点一点露出来
        clipper: const _HeightClipper(),
        child: AnimatedSize(
          duration: Motion.select,
          curve: Motion.slide,
          alignment: AlignmentDirectional.topStart,
          clipBehavior: Clip.none,
          child: AnimatedSwitcher(
            duration: Motion.fade,
            // 退场的那一份是倒着走的：两边都用后半段，正好一个走完另一个才开始
            switchInCurve: const Interval(0.5, 1),
            switchOutCurve: const Interval(0.5, 1),
            // 新旧两份都顶着起始的那个角。高度只跟着新的那一份走；退场的那一份原位淡出，不撑着高度
            layoutBuilder: (current, previous) => Stack(
              alignment: AlignmentDirectional.topStart,
              clipBehavior: Clip.none,
              children: [
                // 退场的那一份不参与定大小，也不被新的那一份的宽度压窄（长名字换成短名字时，旧的不能
                // 在淡出的这一小段里被重新折行）：最宽和这一块原来能用的宽度一样，原来折两行的仍是两行
                for (final p in previous)
                  PositionedDirectional(
                    start: 0,
                    top: 0,
                    // 退场的那一份不进读屏，也不接键盘焦点
                    child: ExcludeFocus(
                      child: ExcludeSemantics(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: box.hasBoundedWidth ? box.maxWidth : double.infinity),
                          child: p,
                        ),
                      ),
                    ),
                  ),
                ?current,
              ],
            ),
            child: KeyedSubtree(key: ValueKey(id), child: child),
          ),
        ),
      ),
    );
  }
}

/// 只切上下，左右不切。
class _HeightClipper extends CustomClipper<Rect> {
  const _HeightClipper();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-10000, 0, 10000, size.height);

  @override
  bool shouldReclip(_HeightClipper oldClipper) => false;
}

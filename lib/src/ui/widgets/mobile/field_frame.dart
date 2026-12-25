import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:material_ui/material_ui.dart';

/// 输入框的焦点框：里面的输入框获得焦点时，整块一圈 2 宽的深蓝框；出错时是红框
/// （没聚焦也在）。没聚焦、没出错时没有任何线。
///
/// 为什么不用 `InputDecoration` 自己的边框：
/// - 底线（`UnderlineInputBorder`）只加深下边一条，两头还会沿着圆角翘起来，不像是这一块
///   自己的状态；
/// - 外框（`OutlineInputBorder`）配上常驻在上面的标签，会把标签顶到边框上、在边框上开缺口，
///   标签的位置跟着变。
/// 所以框画在输入框的上面一层：不占位，输入框的大小和标签的位置都不变，也不挡点击。
/// 输入框自己的各种边框都不画线（要保留圆角的话给一个不画线的边框）。
///
/// [radius] 是这一块自己的圆角（按它在一组拼块里的位置）。
class FieldFrame extends StatefulWidget {
  const FieldFrame({super.key, required this.radius, this.error = false, required this.child});

  final BorderRadius radius;
  final bool error;
  final Widget child;

  @override
  State<FieldFrame> createState() => _FieldFrameState();
}

class _FieldFrameState extends State<FieldFrame> {
  bool _focused = false;

  /// 框现在（或者正在淡出时，刚才）是不是红的：撤掉红框时它红着淡出，不先变成聚焦的颜色。
  bool _red = false;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final shown = _focused || widget.error;
    if (shown) _red = widget.error;
    return Focus(
      // 只用来知道里面有没有焦点：自己不接焦点，也不在 Tab 的顺序里
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: shown ? 1 : 0,
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.press,
                // 颜色直接取色调，不做渐变（不追着色调跑）
                child: DecoratedBox(
                  key: const ValueKey('field-frame'),
                  decoration: BoxDecoration(
                    borderRadius: widget.radius,
                    border: Border.all(color: _red ? tone.bad : tone.sel, width: 2),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

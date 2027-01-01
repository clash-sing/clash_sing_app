import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:material_ui/material_ui.dart';

/// 在原地展开 / 收起的一段内容。
///
/// 展开和收起是同一个动作的正放和倒放：高度从上往下露出来，收起时从下往上收回去，
/// 内容一直在，收完才撤掉。不能写成「`open` 一变就把内容换成空的、再让高度慢慢收」：
/// 那样收起时内容先消失，露出一块空白，然后才合上。
///
/// 时长和曲线跟主页的代理组展开区一样（[Motion.open]、[Motion.close]）。
class Unfold extends StatefulWidget {
  const Unfold({super.key, required this.open, this.fade = false, required this.child});

  final bool open;

  /// 内容在高度露出六成以后才淡入，收起时先淡掉再合上。只有一两行字时用：不淡、或者一开始就淡入，
  /// 会看到字和按钮被横着切开。
  final bool fade;

  /// 展开时显示的内容。收起着的时候不会被构建。
  final Widget child;

  @override
  State<Unfold> createState() => _UnfoldState();
}

class _UnfoldState extends State<Unfold> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Motion.open,
    reverseDuration: Motion.close,
    value: widget.open ? 1 : 0,
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Motion.slide,
    reverseCurve: Motion.slide.flipped,
  );

  late final Animation<double> _opacity = _t.drive(CurveTween(curve: const Interval(0.6, 1)));

  @override
  void didUpdateWidget(Unfold old) {
    super.didUpdateWidget(old);
    if (old.open == widget.open) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = widget.open ? 1 : 0;
    } else {
      widget.open ? _c.forward() : _c.reverse();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        // 收到头了：撤掉内容，只占一条零高的宽
        if (_c.value == 0 && !widget.open) return const SizedBox(width: double.infinity);
        return ClipRect(
          child: Align(
            // 内容可能比这一栏窄（按钮折行以后）：靠左，和上下的内容对齐
            alignment: AlignmentDirectional.topStart,
            heightFactor: _t.value,
            // 正在收起的内容不再接点击（例如收到一半的「删除」）
            child: IgnorePointer(
              ignoring: !widget.open,
              child: widget.fade ? FadeTransition(opacity: _opacity, child: widget.child) : widget.child,
            ),
          ),
        );
      },
    );
  }
}

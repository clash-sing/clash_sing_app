import 'package:material_ui/material_ui.dart';

/// 标出滚动列表里最后一个能拿焦点的项：里面拿到焦点时，列表滚到底；
/// [TvListEnd.top] 标出第一个，拿到焦点时滚到顶。
///
/// 方向键把焦点交给一项时，框架只滚到这一项的下边刚好露出来，列表下面的留白
/// （电视的安全区、拿到焦点放大的那一点）还在屏幕外，描边会贴着屏幕底边或者被切掉。
/// 下面没有别的项了，按方向键再也滚不出这段留白，所以在这里补上。第一项上面有组名时也一样：
/// 往上走回第一项，组名留在屏幕外面。
///
/// 本身不能拿焦点，也不进方向遍历。哪一项是最后一项会变时，始终包着它、只改 [enabled]：
/// 包与不包会改变部件树的形状，里面拿着焦点的那一项会被重建，焦点就丢了。
class TvListEnd extends StatelessWidget {
  const TvListEnd({super.key, required this.child, this.enabled = true}) : _top = false;

  const TvListEnd.top({super.key, required this.child, this.enabled = true}) : _top = true;

  final Widget child;

  /// 这一项现在是不是最后一项（[TvListEnd.top]：第一项）
  final bool enabled;

  final bool _top;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        final position = focused && enabled ? Scrollable.maybeOf(context)?.position : null;
        if (position == null || !position.hasContentDimensions) return;
        final edge = _top ? position.minScrollExtent : position.maxScrollExtent;
        if (position.pixels != edge) position.jumpTo(edge);
      },
      child: child,
    );
  }
}

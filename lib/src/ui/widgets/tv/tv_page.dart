import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_card.dart';
import 'tv_style.dart';

/// TV 页面的页头：大号标题写在页面底色上（不带底色、没有阴影），右边是页头的动作。
///
/// 页头动作放在 Scaffold 的 appBar 槽里，焦点的遍历顺序和原来的页头按钮一样。
PreferredSizeWidget tvAppBar(BuildContext context, {required String title, List<Widget> actions = const []}) {
  final tone = AppTone.of(context);
  return AppBar(
    toolbarHeight: TvStyle.headerHeight,
    backgroundColor: const Color(0x00000000),
    surfaceTintColor: const Color(0x00000000),
    scrolledUnderElevation: 0,
    elevation: 0,
    automaticallyImplyLeading: false,
    titleSpacing: TvStyle.pageX,
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: TvStyle.pageTitle, fontWeight: FontWeight.w700, color: tone.ink),
    ),
    actions: [
      for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: TvStyle.gap), a],
      const SizedBox(width: TvStyle.pageX),
    ],
  );
}

/// 带文字的胶囊按钮：图标加一个词。电视上的按钮都写字，只有图标的按钮隔着几米认不出来。
class TvChip extends StatelessWidget {
  const TvChip({
    super.key,
    required this.label,
    this.icon,
    this.onActivate,
    this.primary = false,
    this.selected = false,
    this.autofocus = false,
    this.focusNode,
  });

  /// 出现时直接拿到焦点。
  final bool autofocus;

  /// 由外部持有的焦点节点（页面要用方向键把焦点直接交给它时传入）。
  final FocusNode? focusNode;

  final String label;

  /// 图标（可以是会动的图标，例如测速时摆一下的那个）。
  final Widget? icon;
  final VoidCallback? onActivate;

  /// 这一页的主要动作（深蓝底）。
  final bool primary;

  /// 选中、正在用的那一个（深蓝底）。
  final bool selected;

  @override
  Widget build(BuildContext context) {
    // 现在按不了：不带底色、字和图标变淡（有底色的都能按），也拿不到焦点。
    // 变淡直接调颜色，不套一层透明度：透明度要单独合成一层，弱的电视盒子上能省则省
    final enabled = onActivate != null;
    final tone = AppTone.of(context);
    final faded = enabled ? null : (selected ? tone.onSel : tone.ink).withValues(alpha: 0.45);
    return TvCard(
      capsule: true,
      primary: primary && enabled,
      selected: selected,
      color: enabled ? null : const Color(0x00000000),
      minHeight: TvStyle.chipHeight,
      padding: EdgeInsets.fromLTRB(icon == null ? 22 : 16, 8, 22, 8),
      onActivate: onActivate,
      autofocus: autofocus,
      focusNode: focusNode,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            IconTheme.merge(data: IconThemeData(size: 22, color: faded), child: icon!),
            const SizedBox(width: 8),
          ],
          Text(
            label,
            maxLines: 1,
            style: TextStyle(fontSize: TvStyle.body, fontWeight: FontWeight.w700, height: 1.25, color: faded),
          ),
        ],
      ),
    );
  }
}

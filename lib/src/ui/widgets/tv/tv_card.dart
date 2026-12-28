import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_focus.dart';
import 'tv_style.dart';

/// TV 可聚焦卡片：面板底色的一块，拿到焦点时里面一圈描边、底色略深，并放大一点（见 [TvSurface]）。
/// 一组挨着的卡片拼成一个大圆角矩形：圆角由 [radius] 给（`tileRadius`，见 [TvTileColumn]）。
/// OK 键 / 空格 / 点击 触发 [onActivate]。方向键不在这里处理：交给外面（页面自己的按键处理，
/// 或者框架默认的方向遍历）。
///
/// [onActivate] 为 null 时卡片不可聚焦（方向遍历会跳过），
/// 避免纯展示卡片截停遥控器焦点。
class TvCard extends StatefulWidget {
  const TvCard({
    super.key,
    required this.child,
    this.onActivate,
    this.leading,
    this.padding = const EdgeInsets.fromLTRB(20, 14, 16, 14),
    this.selected = false,
    this.checked,
    this.capsule = false,
    this.color,
    this.minHeight = 0,
    this.radius,
    this.primary = false,
    this.autofocus = false,
    this.focusNode,
    this.growRoomX,
  });

  final Widget child;

  /// 拿到焦点放大时左右每边最多多出多少（见 [TvSurface.growRoomX]）。
  final double? growRoomX;

  /// 出现时直接拿到焦点（同按钮的 autofocus）。
  final bool autofocus;

  /// 由外面持有的焦点节点（外面要把焦点直接交给这一块时用）；不给时卡片自己建一个。
  final FocusNode? focusNode;

  /// 这一页的主要动作：深蓝底（见 [TvSurface.primary]）。
  final bool primary;

  /// 激活回调；null 时卡片不可聚焦、不响应激活
  final void Function()? onActivate;

  /// child 前置内容（图标等）
  final Widget? leading;

  final EdgeInsets padding;

  /// 是不是「选中、正在用的那一个」：深蓝底，字换成深蓝上的颜色。
  final bool selected;

  /// 读屏：这一块是一个勾选项时，现在勾没勾。不是勾选项就不给。
  final bool? checked;

  /// 一行高的块画成胶囊。
  final bool capsule;

  /// 底色；不给时是面板色。
  final Color? color;
  final double minHeight;

  /// 每个角的圆角：在一组拼块里时由 `tileRadius` 算出（见 [TvSurface.radius]）。
  final BorderRadius? radius;

  @override
  State<TvCard> createState() => _TvCardState();
}

class _TvCardState extends State<TvCard> {
  final FocusNode _own = FocusNode();

  FocusNode get _node => widget.focusNode ?? _own;

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 读屏：选中只用底色表示，要另外报出来；勾选项报勾没勾
    return Semantics(
      button: widget.onActivate != null ? true : null,
      selected: widget.checked == null ? widget.selected : null,
      checked: widget.checked,
      child: FocusableActionDetector(
        focusNode: _node,
        autofocus: widget.autofocus,
        enabled: widget.onActivate != null,
        // FocusableActionDetector 不主动重建子树，焦点变化需手动触发重建，
        // 否则 hasFocus 驱动的描边和底色不会刷新
        onFocusChange: (_) => setState(() {}),
        // 遥控器 OK 键在 Android 上映射为 Enter/Select；键盘测试用空格
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onActivate?.call(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // 点击时顺带聚焦，与遥控器路径共享同一套聚焦视觉
          onTap: () {
            _node.requestFocus();
            widget.onActivate?.call();
          },
          child: TvSurface(
            focused: _node.hasFocus,
            selected: widget.selected,
            primary: widget.primary,
            capsule: widget.capsule,
            radius: widget.radius,
            color: widget.color,
            padding: widget.padding,
            minHeight: widget.minHeight,
            growRoomX: widget.growRoomX,
            child: DefaultTextStyle.merge(
              style: const TextStyle(fontSize: TvStyle.body),
              child: widget.leading == null
                  ? widget.child
                  : Row(
                      children: [
                        widget.leading!,
                        const SizedBox(width: 16),
                        Expanded(child: widget.child),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// TV 行式条目：最小高度 [TvStyle.hitExtent]，title/subtitle/trailing 布局。
/// 在一组拼块里时按 [radius] 画；单独一行时，只有一行字（没有 [subtitle]）是胶囊，两行是圆角块。
class TvListItem extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final void Function()? onActivate;

  /// 是不是「选中、正在用的那一个」（深蓝底）。
  final bool selected;

  /// 读屏：这一行是勾选项时，现在勾没勾（见 [TvCard.checked]）。
  final bool? checked;

  /// 出现时自己拿焦点（对话框里的默认项）
  final bool autofocus;

  /// 在一组拼块里的圆角（见 [TvTileColumn]）
  final BorderRadius? radius;

  /// 外面要把焦点直接交给这一行时传入
  final FocusNode? focusNode;

  /// 这一行最矮多高（设置页和行内选值的行对齐时传 [TvStyle.optionRowExtent]）
  final double minHeight;

  const TvListItem({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onActivate,
    this.selected = false,
    this.checked,
    this.autofocus = false,
    this.radius,
    this.focusNode,
    this.minHeight = TvStyle.hitExtent,
  });

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final mut = selected ? tone.onSel.withValues(alpha: 0.78) : tone.mut;
    return TvCard(
      onActivate: onActivate,
      selected: selected,
      checked: checked,
      autofocus: autofocus,
      // 按不了的一行不带底色（有底色的都能按）
      color: onActivate == null ? const Color(0x00000000) : null,
      capsule: subtitle == null,
      radius: radius,
      focusNode: focusNode,
      minHeight: minHeight,
      padding: EdgeInsets.fromLTRB(24, subtitle == null ? 12 : 14, 20, subtitle == null ? 12 : 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DefaultTextStyle.merge(
                  style: const TextStyle(fontSize: TvStyle.title, fontWeight: FontWeight.w700, height: 1.3),
                  child: title,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  DefaultTextStyle.merge(
                    style: TextStyle(fontSize: TvStyle.label, height: 1.35, color: mut),
                    child: subtitle!,
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 16), trailing!],
        ],
      ),
    );
  }
}

/// TV 设置行：语义化包装（title/subtitle 为 String）。没有副标题时和同一页行内选值的行一样高
class TvSettingTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final void Function()? onActivate;

  /// 副标题用报警红（开着会影响安全的设置）。
  final bool alarm;

  /// 出现时自己拿焦点（页面的第一项）
  final bool autofocus;

  /// 在一组拼块里的圆角（见 [TvTileColumn]）
  final BorderRadius? radius;

  const TvSettingTile({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onActivate,
    this.alarm = false,
    this.autofocus = false,
    this.radius,
  });

  @override
  Widget build(BuildContext context) {
    return TvListItem(
      title: Text(title),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: alarm ? TextStyle(color: AppTone.of(context).bad, fontWeight: FontWeight.w600) : null,
            ),
      trailing: trailing,
      onActivate: onActivate,
      autofocus: autofocus,
      radius: radius,
      minHeight: TvStyle.optionRowExtent,
    );
  }
}

/// 竖排的一组拼块，和手机的拼块同一条规则：块和块之间隔 [Tiles.gap]，
/// 每一块的每个角，贴着整组外轮廓的用 [Tiles.outer]，其余用 [Tiles.inner]（`tileRadius`）。
/// 每一块由 [tiles] 里对应的函数按算好的圆角建出来。
class TvTileColumn extends StatelessWidget {
  const TvTileColumn({super.key, required this.tiles});

  final List<Widget Function(BorderRadius radius)> tiles;

  @override
  Widget build(BuildContext context) {
    final count = tiles.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(height: Tiles.gap),
          tiles[i](tileRadius(index: i, count: count)),
        ],
      ],
    );
  }
}

/// 不能操作的一行读数：直接写在页面上，不带底色（有底色的都能按）。
class TvInfoRow extends StatelessWidget {
  const TvInfoRow({super.key, required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 20, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontSize: TvStyle.body, fontWeight: FontWeight.w600, color: tone.ink),
            ),
          ),
          const SizedBox(width: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: TvStyle.body,
                color: tone.mut,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

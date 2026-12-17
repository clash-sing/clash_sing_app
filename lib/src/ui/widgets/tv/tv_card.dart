import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_focus.dart';
import 'tv_style.dart';

/// TV 可聚焦卡片：面板底色的一块，拿到焦点时外面一圈框并放大一点（见 [TvSurface]）。
/// OK 键 / 空格 / 点击 触发 [onActivate]；遥控器方向键由框架默认方向遍历处理。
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
    this.capsule = false,
    this.color,
    this.minHeight = 0,
    this.lift = true,
    this.primary = false,
    this.autofocus = false,
    this.focusNode,
  });

  final Widget child;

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

  /// 一行高的块画成胶囊。
  final bool capsule;

  /// 底色；不给时是面板色。
  final Color? color;
  final double minHeight;

  /// 拿到焦点时放大（见 [TvSurface.lift]）。
  final bool lift;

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
    return FocusableActionDetector(
      focusNode: _node,
      autofocus: widget.autofocus,
      enabled: widget.onActivate != null,
      // FocusableActionDetector 不主动重建子树，焦点变化需手动触发重建，
      // 否则 hasFocus 驱动的放大/描边视觉不会刷新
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
        // 上下的留白见 [TvStyle.gap]
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: TvStyle.focusReach),
          child: TvSurface(
            focused: _node.hasFocus,
            selected: widget.selected,
            primary: widget.primary,
            capsule: widget.capsule,
            color: widget.color,
            padding: widget.padding,
            minHeight: widget.minHeight,
            lift: widget.lift,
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
/// 只有一行字（没有 [subtitle]）时是胶囊，两行时是圆角块。
class TvListItem extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final void Function()? onActivate;

  /// 是不是「选中、正在用的那一个」（深蓝底）。
  final bool selected;

  /// 出现时自己拿焦点（对话框里的默认项）
  final bool autofocus;

  const TvListItem({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onActivate,
    this.selected = false,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final mut = selected ? tone.onSel.withValues(alpha: 0.78) : tone.mut;
    return TvCard(
      onActivate: onActivate,
      selected: selected,
      autofocus: autofocus,
      // 按不了的一行不带底色（有底色的都能按）
      color: onActivate == null ? const Color(0x00000000) : null,
      capsule: subtitle == null,
      minHeight: TvStyle.hitExtent,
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

/// TV 设置行：语义化包装（title/subtitle 为 String）
class TvSettingTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final void Function()? onActivate;

  /// 副标题用报警红（开着会影响安全的设置）。
  final bool alarm;

  /// 出现时自己拿焦点（页面的第一项）
  final bool autofocus;

  const TvSettingTile({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onActivate,
    this.alarm = false,
    this.autofocus = false,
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

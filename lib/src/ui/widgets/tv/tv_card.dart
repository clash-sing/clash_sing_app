import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_style.dart';

/// TV 可聚焦卡片：聚焦时放大 + primary 描边 + surfaceContainerHigh 底色。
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
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;

  /// 激活回调；null 时卡片不可聚焦、不响应激活
  final void Function()? onActivate;

  /// child 前置内容（图标等）
  final Widget? leading;

  final EdgeInsets padding;

  @override
  State<TvCard> createState() => _TvCardState();
}

class _TvCardState extends State<TvCard> {
  final FocusNode _node = FocusNode();

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FocusableActionDetector(
      focusNode: _node,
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
        child: AnimatedScale(
          scale: _node.hasFocus ? TvStyle.focusScale : 1.0,
          duration: const Duration(milliseconds: 120),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: widget.padding,
            decoration: BoxDecoration(
              color: _node.hasFocus
                  ? scheme.surfaceContainerHigh
                  : scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(TvStyle.borderRadius),
              border: _node.hasFocus
                  ? Border.all(
                      color: scheme.primary,
                      width: TvStyle.focusBorderWidth,
                    )
                  : Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.4),
                      width: 1,
                    ),
            ),
            child: DefaultTextStyle(
              style: Theme.of(context).textTheme.bodyLarge!,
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

/// TV 行式条目：最小高度 64（TvStyle.hitExtent），title/subtitle/trailing 布局
class TvListItem extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final void Function()? onActivate;

  const TvListItem({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onActivate,
  });

  @override
  Widget build(BuildContext context) {
    return TvCard(
      onActivate: onActivate,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: TvStyle.hitExtent - 32),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  DefaultTextStyle(
                    style: Theme.of(context).textTheme.titleMedium!,
                    child: title,
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    DefaultTextStyle(
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      child: subtitle!,
                    ),
                  ],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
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

  const TvSettingTile({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onActivate,
  });

  @override
  Widget build(BuildContext context) {
    return TvListItem(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing,
      onActivate: onActivate,
    );
  }
}

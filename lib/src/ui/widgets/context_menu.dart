import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 右键菜单里的一项。
class ContextMenuItem {
  const ContextMenuItem({
    required this.label,
    required this.onSelected,
    this.checked,
    this.note,
    this.header,
    this.divider = false,
    this.destructive = false,
  });

  final String label;

  /// 跟在名字后面的一句说明，淡色。
  final String? note;

  /// 这一项是一组的第一个：上面写组名。
  final String? header;

  /// 这一项是另一类动作的第一个：上面隔一条线。
  final bool divider;

  /// 这一项会删掉东西：字用红色。
  final bool destructive;

  /// 这一项是不是当前选中的那个：给了就在前面留出打勾的位置（一组里选一个时用）。
  final bool? checked;
  final VoidCallback onSelected;
}

/// 在 [position]（窗口坐标，例如鼠标事件的 globalPosition）弹出一个菜单；选了哪一项就调它的回调。
Future<void> showContextMenuAt(BuildContext context, Offset position, List<ContextMenuItem> items) {
  final overlay = _rootOverlay(context);
  // 菜单的位置按这一层算。这一层不一定从窗口的左上角开始：Windows 和 macOS 上导航器
  // 在窗口顶条（WindowCaptionBar）下面，不换算的话菜单会往下偏一个顶条的高度
  final at = overlay.globalToLocal(position);
  return _show(context, RelativeRect.fromRect(at & Size.zero, Offset.zero & overlay.size), items);
}

/// 最外层导航器的那一层：菜单开在它上面，位置也按它算。
RenderBox _rootOverlay(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).overlay!.context.findRenderObject()! as RenderBox;

///
/// [minWidth]、[maxHeight]：菜单最窄多宽、最高多高（项多时自己滚动）。
Future<void> _show(
  BuildContext context,
  RelativeRect position,
  List<ContextMenuItem> items, {
  double minWidth = 0,
  double maxHeight = double.infinity,
}) async {
  final tone = AppTone.of(context);
  // 有打勾的项时，别的项也空出那个位置：整个菜单的字从同一条线开始
  final marks = items.any((item) => item.checked != null);
  // 菜单比窗口高时从头列起，打勾的那一项可能在下面看不见：打开后把它滚到中间
  final checked = GlobalKey();
  final checkedIndex = items.indexWhere((item) => item.checked == true);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (checked.currentContext case final item?) Scrollable.ensureVisible(item, alignment: 0.5);
  });
  // 框架默认的宽度：112 到 280
  final width = math.max(112.0, minWidth);
  // 名字后面带说明时，框架默认的最大宽度放不下两段字：放宽，字号放大时跟着放大。比窗口宽时框架会收住
  final widest = items.any((item) => item.note != null) ? 420 * MediaQuery.textScalerOf(context).scale(1) : 280.0;
  final picked = await showMenu<int>(
    context: context,
    // 开在最外层的导航器上：菜单开着的时候，下面的页面不再是最上面的一页，
    // 页面级的快捷键（连接、换页、测速）就不会在菜单背后生效
    useRootNavigator: true,
    position: position,
    // 鼠标操作的平台：点一下菜单就完整地在那里，和系统自己的菜单一样。框架默认用 300 毫秒从一角展开
    popUpAnimationStyle: isDesktopPlatform ? AnimationStyle.noAnimation : null,
    constraints: BoxConstraints(minWidth: width, maxWidth: math.max(width, widest), maxHeight: maxHeight),
    items: [
      for (final (i, item) in items.indexed) ...[
        if (item.divider) const PopupMenuDivider(height: 9),
        if (item.header case final header?)
          PopupMenuItem<int>(
            enabled: false,
            height: 28,
            child: Semantics(
              header: true,
              child: Text(
                header,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tone.mut),
              ),
            ),
          ),
        PopupMenuItem<int>(
          value: i,
          // 手指点的一项不小于 48
          height: isDesktopPlatform ? 34 : 48,
          // 一组里选一个：把「是不是当前这一项」读给读屏（对勾只是画出来的）
          child: Semantics(
            selected: item.checked,
            child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (marks)
                SizedBox(
                  key: i == checkedIndex ? checked : null,
                  width: 26,
                  child: item.checked == true ? Icon(CsIcons.check, size: 18, color: tone.ink) : null,
                ),
              // 带可变内容的一项（例如主机名）可能比菜单的最大宽度长：收在菜单之内，放不下就省略。
              // 后面有说明时名字都是固定的短词：占多少算多少，剩下的全给说明（两段都可伸缩的话
              // 框架会对半分，名字没用完的那一半空着，说明却被截断）
              Flexible(
                flex: item.note == null ? 1 : 0,
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppType.s13,
                    // 鼠标操作的平台：平时常规，选中的那一项粗体，不只靠前面的勾
                    fontWeight: !isDesktopPlatform
                        ? FontWeight.w600
                        : item.checked == true
                        ? FontWeight.w700
                        : FontWeight.w400,
                    color: item.destructive ? tone.bad : tone.ink,
                  ),
                ),
              ),
              if (item.note case final note?) ...[
                const SizedBox(width: 16),
                Flexible(
                  child: Text(
                    note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: tone.mut),
                  ),
                ),
              ],
            ],
          ),
          ),
        ),
      ],
    ],
  );
  if (picked != null) items[picked].onSelected();
}

/// 在 [anchor] 这个部件的下沿弹出菜单（按钮点开的菜单用）：菜单的一条边和按钮对齐。
///
/// [field]：[anchor] 是一个下拉框。菜单从框下 4 开始、左边对齐、不比框窄；下面放不下时菜单自己滚动，
/// 不往上移盖住框。
Future<void> showMenuBelow(BuildContext anchor, List<ContextMenuItem> items, {bool alignEnd = false, bool field = false}) {
  final box = anchor.findRenderObject()! as RenderBox;
  final overlay = _rootOverlay(anchor);
  final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
  // 给一个和按钮同宽、贴在它下面的零高矩形：框架按它的左右两边决定菜单往哪边对齐
  final top = topLeft.dy + box.size.height;
  if (alignEnd) {
    // 菜单的右边和这个部件的右边对齐（一行右边的下拉）。框架的规则：给的位置「左边距大于
    // 右边距」时菜单靠右边距摆。所以右边距给实际的值，左边距给整个宽度（一定更大）
    final right = overlay.size.width - (topLeft.dx + box.size.width);
    return _show(
      anchor,
      RelativeRect.fromLTRB(overlay.size.width, top + 2, right, overlay.size.height - top - 2),
      items,
    );
  }
  if (field) {
    // 右边距比左边距大时，框架把菜单的左边放在左边距上（和上面反过来）
    return _show(
      anchor,
      RelativeRect.fromLTRB(topLeft.dx, top + 4, topLeft.dx + 1, 0),
      items,
      minWidth: box.size.width,
      // 框架给窗口四边留 8
      maxHeight: overlay.size.height - top - 4 - 8,
    );
  }
  final rect = Rect.fromLTWH(topLeft.dx, top + 4, box.size.width, 0);
  return _show(anchor, RelativeRect.fromRect(rect, Offset.zero & overlay.size), items);
}

/// 同一份菜单给读屏的自定义操作（每一项一个）。没有菜单项时是 null。
///
/// 要挂在拿读屏焦点的那一块自己的语义节点上（例如 [Pressable] 的 customSemanticsActions）：
/// 包在外面的、不成节点的语义注解会并到再外面的节点（整张列表）上，读屏停在一行上时找不到，
/// 几行同名的操作还会互相顶掉。
Map<CustomSemanticsAction, VoidCallback>? contextMenuSemanticsActions(List<ContextMenuItem> items) =>
    items.isEmpty ? null : {for (final item in items) CustomSemanticsAction(label: item.label): item.onSelected};

/// 给 [child] 加右键菜单。
///
/// 三种打开方式是同一份菜单：鼠标右键点；键盘焦点在里面时按菜单键或 Shift+F10；
/// 读屏的自定义操作（每一项一个，由 [child] 里拿焦点的那一块挂上，见 [contextMenuSemanticsActions]）。
/// 左键、回车仍归 [child] 自己。
/// [items] 为空时什么都不做（但包的层数不变）。
class ContextMenuRegion extends StatelessWidget {
  const ContextMenuRegion({super.key, required this.items, required this.child, this.onOpenChanged});

  final List<ContextMenuItem> items;

  /// 菜单打开、关上时各叫一次：菜单开着时 [child] 可以一直画成鼠标停着的样子，看得出是对哪一项的。
  /// 关上时这一块可能已经不在了（列表重新排过）：接的一方自己看还在不在。
  final ValueChanged<bool>? onOpenChanged;
  final Widget child;

  Future<void> _open(BuildContext context, Offset position) async {
    onOpenChanged?.call(true);
    await showContextMenuAt(context, position, items);
    onOpenChanged?.call(false);
  }

  @override
  Widget build(BuildContext context) {
    // 没有菜单项时也包同样的几层（只是什么都不做）：菜单项时有时无的地方（出口地址遮蔽以后
    // 没有「复制地址」），里面的控件不会因为外面多一层少一层而被重建、丢掉键盘焦点
    final none = items.isEmpty;
    return Shortcuts(
      // 没有菜单项时不接这两个键：让它们传给外面
      shortcuts: none
          ? const <ShortcutActivator, Intent>{}
          : const {
              SingleActivator(LogicalKeyboardKey.contextMenu): _OpenContextMenuIntent(),
              SingleActivator(LogicalKeyboardKey.f10, shift: true): _OpenContextMenuIntent(),
            },
      child: Actions(
        actions: {
          _OpenContextMenuIntent: CallbackAction<_OpenContextMenuIntent>(
            onInvoke: (_) {
              // 键盘打开：菜单出在这一块的中间
              final box = context.findRenderObject();
              if (!none && box is RenderBox && box.attached) {
                _open(context, box.localToGlobal(box.size.center(Offset.zero)));
              }
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: none ? HitTestBehavior.deferToChild : HitTestBehavior.translucent,
          // 右键不是读屏的操作（读屏走 child 里那一块的自定义操作）：不在语义树里留一个没有名字的可点节点
          excludeFromSemantics: true,
          onSecondaryTapUp: none ? null : (details) => _open(context, details.globalPosition),
          child: child,
        ),
      ),
    );
  }
}

class _OpenContextMenuIntent extends Intent {
  const _OpenContextMenuIntent();
}

/// 选中文字以后右键出来的菜单（复制、全选），给 [SelectionArea] 和输入框的 contextMenuBuilder 用。
///
/// 鼠标操作的平台：和 [showContextMenuAt] 是一个样子。触控的平台用系统的那一种。
Widget buildTextMenu(BuildContext context, TextSelectionToolbarAnchors anchors, List<ContextMenuButtonItem> items) {
  if (!isDesktopPlatform) return AdaptiveTextSelectionToolbar.buttonItems(anchors: anchors, buttonItems: items);
  if (items.isEmpty) return const SizedBox.shrink();
  final tone = AppTone.of(context);
  final theme = Theme.of(context);
  final menu = theme.popupMenuTheme;
  return SafeArea(
    minimum: const EdgeInsets.all(8),
    child: CustomSingleChildLayout(
      delegate: DesktopTextSelectionToolbarLayoutDelegate(anchor: anchors.primaryAnchor - const Offset(8, 8)),
      child: Material(
        key: const ValueKey('text-menu'),
        color: menu.color,
        elevation: menu.elevation ?? 2,
        shape: menu.shape,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in items)
                  InkWell(
                    onTap: item.onPressed,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 112, minHeight: 34),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        // Mac 上系统的词是「拷贝」，和菜单栏「编辑」里一样
                        defaultTargetPlatform == TargetPlatform.macOS && item.type == ContextMenuButtonType.copy
                            ? S.of(context).menuCopy
                            : AdaptiveTextSelectionToolbar.getButtonLabel(context, item),
                        maxLines: 1,
                        style: theme.textTheme.labelLarge!.copyWith(
                          fontSize: AppType.s13,
                          fontWeight: FontWeight.w400,
                          color: tone.ink,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// 输入框的右键菜单，见 [buildTextMenu]。
Widget buildFieldMenu(BuildContext context, EditableTextState field) => isDesktopPlatform
    ? buildTextMenu(context, field.contextMenuAnchors, field.contextMenuButtonItems)
    : AdaptiveTextSelectionToolbar.editableText(editableTextState: field);

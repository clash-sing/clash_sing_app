import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 右键菜单里的一项。
class ContextMenuItem {
  const ContextMenuItem({required this.label, required this.onSelected, this.checked});

  final String label;

  /// 这一项是不是当前选中的那个：给了就在前面留出打勾的位置（一组里选一个时用）。
  final bool? checked;
  final VoidCallback onSelected;
}

/// 在 [position]（屏幕坐标）弹出一个菜单；选了哪一项就调它的回调。
Future<void> showContextMenuAt(BuildContext context, Offset position, List<ContextMenuItem> items) {
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  return _show(context, RelativeRect.fromRect(position & Size.zero, Offset.zero & overlay.size), items);
}

Future<void> _show(BuildContext context, RelativeRect position, List<ContextMenuItem> items) async {
  final tone = AppTone.of(context);
  final picked = await showMenu<int>(
    context: context,
    position: position,
    items: [
      for (final (i, item) in items.indexed)
        PopupMenuItem<int>(
          value: i,
          height: 40,
          // 一组里选一个：把「是不是当前这一项」读给读屏（对勾只是画出来的）
          child: Semantics(
            selected: item.checked,
            child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item.checked != null)
                SizedBox(
                  width: 26,
                  child: item.checked! ? Icon(CsIcons.check, size: 18, color: tone.ink) : null,
                ),
              Text(
                item.label,
                style: TextStyle(fontSize: AppType.s13, fontWeight: FontWeight.w600, color: tone.ink),
              ),
            ],
          ),
          ),
        ),
    ],
  );
  if (picked != null) items[picked].onSelected();
}

/// 在 [anchor] 这个部件的下沿弹出菜单（按钮点开的菜单用）：菜单的一条边和按钮对齐。
Future<void> showMenuBelow(BuildContext anchor, List<ContextMenuItem> items, {bool alignEnd = false}) {
  final box = anchor.findRenderObject()! as RenderBox;
  final overlay = Overlay.of(anchor).context.findRenderObject()! as RenderBox;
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
  final rect = Rect.fromLTWH(topLeft.dx, top + 4, box.size.width, 0);
  return _show(anchor, RelativeRect.fromRect(rect, Offset.zero & overlay.size), items);
}

/// 给 [child] 加右键菜单。
///
/// 三种打开方式是同一份菜单：鼠标右键点；键盘焦点在里面时按菜单键或 Shift+F10；
/// 读屏的自定义操作（每一项一个）。左键、回车仍归 [child] 自己。
/// [items] 为空时不加任何东西。
class ContextMenuRegion extends StatelessWidget {
  const ContextMenuRegion({super.key, required this.items, required this.child});

  final List<ContextMenuItem> items;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return child;
    return Semantics(
      customSemanticsActions: {
        for (final item in items) CustomSemanticsAction(label: item.label): item.onSelected,
      },
      child: Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.contextMenu): _OpenContextMenuIntent(),
          SingleActivator(LogicalKeyboardKey.f10, shift: true): _OpenContextMenuIntent(),
        },
        child: Actions(
          actions: {
            _OpenContextMenuIntent: CallbackAction<_OpenContextMenuIntent>(
              onInvoke: (_) {
                // 键盘打开：菜单出在这一块的中间
                final box = context.findRenderObject();
                if (box is RenderBox && box.attached) {
                  showContextMenuAt(context, box.localToGlobal(box.size.center(Offset.zero)), items);
                }
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onSecondaryTapUp: (details) => showContextMenuAt(context, details.globalPosition, items),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _OpenContextMenuIntent extends Intent {
  const _OpenContextMenuIntent();
}

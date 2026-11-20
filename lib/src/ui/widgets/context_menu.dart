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

/// 在 [position]（屏幕坐标）弹出一个菜单，返回选了第几项；没选返回 null。
Future<void> showContextMenuAt(BuildContext context, Offset position, List<ContextMenuItem> items) async {
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final tone = AppTone.of(context);
  final picked = await showMenu<int>(
    context: context,
    position: RelativeRect.fromRect(position & Size.zero, Offset.zero & overlay.size),
    items: [
      for (final (i, item) in items.indexed)
        PopupMenuItem<int>(
          value: i,
          height: 40,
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
    ],
  );
  if (picked != null) items[picked].onSelected();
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

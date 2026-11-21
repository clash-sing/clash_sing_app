import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 按 Esc 返回上一页。
///
/// 框架里 Esc 只关对话框、底部面板这类弹出层；普通页面不响应，桌面上进了二级页面就只能
/// 用鼠标点返回。按键事件没人处理时会沿着焦点树往上传：这里在导航器外面接住没人要的 Esc，
/// 交给导航器。走的是 [NavigatorState.maybePop]，页面自己不让返回时（保存中）照样不返回；
/// 已经在第一页时不处理。弹出层自己处理了 Esc，事件到不了这里。
class EscToBack extends StatelessWidget {
  const EscToBack({super.key, required this.navigatorKey, required this.child});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Focus(
      // 只听事件，自己不要焦点，也不进 Tab 的顺序
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
        final navigator = navigatorKey.currentState;
        if (navigator == null || !navigator.canPop()) return KeyEventResult.ignored;
        // 最上面是一个不让点外面关掉的弹出层（正在执行的操作）：Esc 也不关它
        Route<dynamic>? top;
        navigator.popUntil((route) {
          top = route;
          return true;
        });
        final current = top;
        // 对话框形式的二级页面例外：它不让点外面关（里面可能填了东西），但 Esc 是「返回」，照常处理
        if (current is ModalRoute &&
            current is PopupRoute &&
            !current.barrierDismissible &&
            current is! DesktopDialogRoute) {
          return KeyEventResult.ignored;
        }
        navigator.maybePop();
        return KeyEventResult.handled;
      },
      child: child,
    );
  }
}

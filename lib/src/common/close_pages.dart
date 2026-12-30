import 'package:flutter/widgets.dart';

/// 一层一层关掉 [navigator] 上盖着的页和弹框，回到最下面那一页；全关掉了返回 true。
/// 用 maybePop：没保存的表单会先问「放弃修改？」。选「放弃」接着关，选「继续编辑」留在原处，返回 false。
/// [retry]：有的页第一次返回只做一件小事（退出多选、取消正在进行的保存），不离开。没有问什么、
/// 只是留在原处的，同一页再试一次。
Future<bool> closePagesAbove(NavigatorState? navigator, {bool retry = false}) async {
  Route<dynamic>? retried;
  while (navigator != null && navigator.canPop()) {
    final top = _topRoute(navigator);
    await navigator.maybePop();
    // 不让关的页也会让 maybePop 返回 true，所以看它还在不在
    if (!top.isActive) continue;
    final question = _topRoute(navigator);
    if (question == top) {
      if (!retry || retried == top) return false;
      retried = top;
      // 它改了状态，等画出来才放行
      await WidgetsBinding.instance.endOfFrame;
      continue;
    }
    await question.popped;
    // 答案先回到表单那边，由它决定关不关自己
    await Future<void>.delayed(Duration.zero);
    if (top.isActive) return false;
  }
  return true;
}

/// 最上面的路由。谓词第一次就返回 true，不关任何东西。
Route<dynamic> _topRoute(NavigatorState navigator) {
  late Route<dynamic> top;
  navigator.popUntil((route) {
    top = route;
    return true;
  });
  return top;
}

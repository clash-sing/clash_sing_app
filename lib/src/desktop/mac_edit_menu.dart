import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Mac 菜单栏「编辑」里由这边执行的几项（原生侧见 MainFlutterWindow.swift 的 ClashSingApplication）。
///
/// 系统把菜单里的「剪切」「粘贴」「删除」发给 Flutter 收字用的那个隐藏输入框，改动不会回到界面上的输入框，
/// 看起来像没有反应。按键（⌘X、⌘V）不经过菜单，没有这个问题；「拷贝」只读，用系统自己的就行。
enum MacEditCommand {
  undo,
  redo,
  cut,
  paste,
  delete,
  selectAll;

  /// 在正在编辑的输入框上执行；没有在编辑时什么都不做。
  void run() {
    final context = primaryFocus?.context;
    if (context == null) return;
    const cause = SelectionChangedCause.toolbar;
    Actions.maybeInvoke(context, switch (this) {
      undo => const UndoTextIntent(cause),
      redo => const RedoTextIntent(cause),
      cut => const CopySelectionTextIntent.cut(cause),
      paste => const PasteTextIntent(cause),
      delete => const DeleteCharacterIntent(forward: true),
      selectAll => const SelectAllTextIntent(cause),
    });
  }
}

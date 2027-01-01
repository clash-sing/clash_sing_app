import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// Windows 上等用户确认管理员权限、以及确认以后等系统做完时，对话框里的那一行。
///
/// 图标是静止的，不放转圈：确认窗口可能停很久，没有显卡的电脑上转圈每秒画几十帧、占满处理器，
/// 要装的服务反而等着处理器。所以 [text] 要点「是」之前和之后都说得通。
class AdminPromptWaiting extends StatefulWidget {
  const AdminPromptWaiting(this.text, {super.key, this.title});

  final String text;

  /// 对话框换上的标题。给了就在出现时连同 [text] 一起交给读屏播报：按钮收起了，焦点没有落点，
  /// 读屏自己不会读。调用处自己播报的不给。
  final String? title;

  @override
  State<AdminPromptWaiting> createState() => _AdminPromptWaitingState();
}

class _AdminPromptWaitingState extends State<AdminPromptWaiting> {
  static const _style = TextStyle(fontSize: 13, height: 1.5);
  var _announced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final title = widget.title;
    if (_announced || title == null) return;
    _announced = true;
    announceInDialog(context, '$title\n${widget.text}');
  }

  @override
  Widget build(BuildContext context) {
    // 折成多行、放大字号时，图标都对着第一行
    final line = MediaQuery.textScalerOf(context).scale(_style.fontSize!) * _style.height!;
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: line,
            child: Icon(Icons.shield_outlined, size: 18, applyTextScaling: true, color: AppTone.of(context).sel),
          ),
          const SizedBox(width: 10),
          Flexible(child: Text(widget.text, style: _style)),
        ],
      ),
    );
  }
}

/// 对话框里标题和说明原地换掉时交给读屏播报。不用 liveRegion：Windows 上 Flutter 没有把它交给系统。
void announceInDialog(BuildContext context, String text) =>
    SemanticsService.sendAnnouncement(View.of(context), text, Directionality.of(context));

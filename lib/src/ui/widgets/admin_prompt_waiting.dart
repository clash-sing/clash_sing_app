import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:material_ui/material_ui.dart';

/// Windows 上等用户确认管理员权限时，对话框里的那一行。
///
/// 图标是静止的，不放转圈：确认窗口可能停很久，没有显卡的电脑上转圈每秒画几十帧、占满处理器，
/// 要装的服务反而等着处理器。
class AdminPromptWaiting extends StatelessWidget {
  const AdminPromptWaiting(this.text, {super.key, this.liveRegion = true});

  final String text;

  /// 按钮收起、换成这一行时读屏要播报，不然不知道状态变了。调用处自己播报的传 false。
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: liveRegion,
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Row(
          children: [
            Icon(Icons.shield_outlined, size: 18, color: AppTone.of(context).sel),
            const SizedBox(width: 10),
            Flexible(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.5))),
          ],
        ),
      ),
    );
  }
}

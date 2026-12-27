import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上打开一块小对话框。[builder] 给的一般是 [DesktopPanel]。
///
/// 窗口顶上那一条在导航器外面，压暗的那一层盖不到它：开着的时候记一个数，它自己跟着压暗
/// （见 [DesktopDialogRoute.open]）。直接用 showDialog 的话，顶条会亮着。
Future<T?> showDesktopDialog<T>(
  BuildContext context, {
  bool barrierDismissible = true,
  required WidgetBuilder builder,
}) async {
  DesktopDialogRoute.open.value++;
  try {
    return await showDialog<T>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: barrierDismissible,
      barrierColor: DesktopDialogRoute.scrimOf(context),
      animationStyle: AnimationStyle(duration: Motion.fade, reverseDuration: Motion.fade),
      builder: builder,
    );
  } finally {
    if (DesktopDialogRoute.open.value > 0) DesktopDialogRoute.open.value--;
  }
}

/// 小对话框的那块面板：标题，说明或别的内容，右下角一排键。
class DesktopPanel extends StatelessWidget {
  const DesktopPanel({
    super.key,
    required this.name,
    required this.title,
    this.message,
    this.content,
    this.actions = const [],
    this.maxWidth = 360,
  });

  /// 这块对话框的代号：面板的 key 是「代号-panel」，读屏那一层是「代号-route」。
  final String name;
  final String title;

  /// 标题下面的一段说明。
  final String? message;

  /// 说明以外的内容，排在说明下面。
  final Widget? content;

  /// 右下角的键，按「取消在前、主动作在后」写；先后按平台的习惯排（见 [dialogActions]）。
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final message = this.message;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Material(
            key: ValueKey('$name-panel'),
            color: DesktopLook.sheet(tone, Theme.of(context).brightness),
            elevation: 12,
            shadowColor: tone.shadow.withValues(alpha: 0.4),
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.all(Radius.circular(18)),
              side: DesktopLook.edge(tone),
            ),
            // 对读屏是一个有名字的对话框：打开时读出标题，不是只读到落了焦点的那颗键
            child: Semantics(
              key: ValueKey('$name-route'),
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: title,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 10, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 标题和内容放不下时自己滚动，键留在下面：说明里带着很长的名字、字号很大、
                    // 窗口很矮时不把键挤到窗口外面。放不下时滚动条一直显示（不只在滚动、悬停时），
                    // 被切在两行之间时也看得出下面还有。右边 22 的内边距有 12 挪进滚动区里，
                    // 一直显示的滑块落在这段空白里，不压在内容最右边；下面那排键也留出同样的 12，位置不变
                    Flexible(
                      child: ScrollbarTheme(
                        data: ScrollbarTheme.of(context).copyWith(thumbVisibility: const WidgetStatePropertyAll(true)),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(right: 12),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: tone.ink),
                                ),
                              ),
                              if (message != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(message, style: TextStyle(fontSize: 13, height: 1.5, color: tone.mut)),
                                ),
                              ?content,
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (actions.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      // 一行放不下（键上的词很长、字号很大）时换行，先后不变
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: dialogActions(actions),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [DesktopPanel] 右下角的一颗键。
class DesktopPanelButton extends StatelessWidget {
  const DesktopPanelButton({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.destructive = false,
    this.autofocus = false,
  });

  final String label;
  final VoidCallback onTap;

  /// 主动作：深蓝的底；[destructive] 时是红底。其余是填充色的底。
  final bool primary;
  final bool destructive;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final (color, ink) = !primary
        ? (DesktopLook.fill(tone), tone.ink)
        : destructive
        ? (tone.bad, tone.page)
        : (tone.sel, tone.onSel);
    return Capsule(
      size: CapsuleSize.header,
      // 这一排换行排、高度不写死：键跟着系统字号长高，字不贴到上下边
      ghost: false,
      color: color,
      autofocus: autofocus,
      onTap: onTap,
      child: CapsuleLabel(label, size: CapsuleSize.header, color: ink),
    );
  }
}

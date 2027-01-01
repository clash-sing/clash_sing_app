import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:material_ui/material_ui.dart';

/// 键盘快捷键一览（桌面的设置页里）：窗口中间的对话框，换页和操作各一栏。每行一条，左边做什么，右边按什么。
///
/// 快捷键看不见，不列出来等于没有。内容和 [desktopCommandFor] 是同一份：写法由
/// [desktopShortcutLabel] 给，这里只配上说明。
void showShortcutsSheet(BuildContext context) {
  showDesktopDialog<void>(
    context,
    builder: (dialogContext) {
      final l10n = S.of(dialogContext);
      (String, String) row(String what, DesktopCommand command) => (what, desktopShortcutLabel(command));
      return DesktopPanel(
        name: 'shortcuts',
        maxWidth: 560,
        title: l10n.keyboardShortcuts,
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _Columns(
            first: _Group(l10n.shortcutPages, [
              row(l10n.navHome, DesktopCommand.home),
              row(l10n.navProxies, DesktopCommand.proxies),
              // 和侧栏那一项同一个词
              row(l10n.subscriptions, DesktopCommand.subscriptions),
              row(l10n.navRules, DesktopCommand.rules),
              row(l10n.navSettings, DesktopCommand.settings),
              row(l10n.logs, DesktopCommand.openLogs),
            ]),
            second: _Group(l10n.shortcutActions, [
              row(l10n.shortcutToggle, DesktopCommand.togglePower),
              row(l10n.shortcutSearch, DesktopCommand.search),
              // 写全称：表里没有节点页的上下文，按钮上的短词（「测速」/ "Test"）看不出测的是什么
              row(l10n.testLatency, DesktopCommand.testLatency),
              row(l10n.addSubscription, DesktopCommand.addSubscription),
              (l10n.shortcutBack, backShortcutLabel()),
              // 订阅行的更新、编辑、删除，规则行换去向，都在右键菜单里：键盘也要打得开
              (l10n.shortcutContextMenu, contextMenuShortcutLabel()),
            ]),
          ),
        ),
        actions: [
          DesktopPanelButton(
            key: const ValueKey('shortcuts-close'),
            label: MaterialLocalizations.of(dialogContext).closeButtonLabel,
            autofocus: true,
            onTap: () => Navigator.pop(dialogContext),
          ),
        ],
      );
    },
  );
}

/// 两栏并排；窄到一栏放不下一条时上下排。
class _Columns extends StatelessWidget {
  const _Columns({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 440 * MediaQuery.textScalerOf(context).scale(1)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 14), second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 32),
          Expanded(child: second),
        ],
      );
    },
  );
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.rows);

  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(fontSize: AppType.s12, fontWeight: FontWeight.w700, color: tone.mut),
            ),
          ),
        ),
        for (final (what, keys) in rows)
          // 读屏：一行读成一句
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      what,
                      style: TextStyle(fontSize: AppType.s13, color: tone.ink),
                    ),
                  ),
                  const SizedBox(width: 12),
                  DecoratedBox(
                    // 键帽只描边、不填底色：这套界面里有底色的都能点，它不能点
                    decoration: BoxDecoration(
                      border: Border.all(color: tone.mut.withValues(alpha: 0.5)),
                      borderRadius: const BorderRadius.all(Radius.circular(6)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      child: Text(
                        keys,
                        style: TextStyle(
                          fontSize: AppType.s12,
                          fontWeight: FontWeight.w700,
                          color: tone.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:material_ui/material_ui.dart';

/// 键盘快捷键一览（桌面的设置页里）：每行一条，左边做什么，右边按什么。
///
/// 快捷键看不见，不列出来等于没有。内容和 [desktopCommandFor] 是同一份：写法由
/// [desktopShortcutLabel] 给，这里只配上说明。
void showShortcutsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final tone = AppTone.of(sheetContext);
      final l10n = S.of(sheetContext);
      final rows = <(String, String)>[
        (l10n.navHome, desktopShortcutLabel(DesktopCommand.home)),
        (l10n.navProxies, desktopShortcutLabel(DesktopCommand.proxies)),
        (l10n.navProfiles, desktopShortcutLabel(DesktopCommand.subscriptions)),
        (l10n.appendRules, desktopShortcutLabel(DesktopCommand.rules)),
        (l10n.navSettings, desktopShortcutLabel(DesktopCommand.settings)),
        (l10n.shortcutToggle, desktopShortcutLabel(DesktopCommand.togglePower)),
        (l10n.searchProxies, desktopShortcutLabel(DesktopCommand.searchProxies)),
        (l10n.testLatency, desktopShortcutLabel(DesktopCommand.testLatency)),
        (l10n.addSubscription, desktopShortcutLabel(DesktopCommand.addSubscription)),
        (l10n.logs, desktopShortcutLabel(DesktopCommand.openLogs)),
        (l10n.shortcutBack, 'Esc'),
      ];
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.keyboardShortcuts,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: tone.ink),
                      ),
                    ),
                  ),
                  for (final (what, keys) in rows)
                    // 读屏：一行读成一句
                    MergeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(what, style: TextStyle(fontSize: 14, color: tone.ink)),
                            ),
                            const SizedBox(width: 12),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: tone.card,
                                borderRadius: const BorderRadius.all(Radius.circular(8)),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                child: Text(
                                  keys,
                                  style: TextStyle(
                                    fontSize: 13,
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
              ),
            ),
          ),
        ),
      );
    },
  );
}

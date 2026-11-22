import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 执行一次更新检查并按 [userTriggered] 呈现结果:
/// - 发现新版本:两种模式都弹对话框,引导前往 Release 页面下载;
/// - 用户触发且已是最新:SnackBar 提示;
/// - 用户触发且检查失败:SnackBar 错误提示;
/// - 静默模式(启动自动检查)失败:仅记日志,不打扰用户。
///
/// 供设置页「检查更新」与启动时自动检查两个入口共用。
Future<void> checkForUpdatesAndNotify(BuildContext context, {required bool userTriggered}) async {
  // l10n 与错误文案在 await 之前取好,避免跨 async gap 使用 context
  final l10n = S.of(context);
  final checker = UpdateChecker.instance;
  try {
    final tag = await checker.fetchLatestTagName();
    final hasUpdate = compareVersions(stripTagPrefix(tag), checker.currentVersion) > 0;
    if (!hasUpdate) {
      if (userTriggered) {
        SnackBarUtil.showSuccess(l10n.alreadyLatest);
      }
      return;
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.updateAvailableTitle),
          content: Text(l10n.updateAvailableMessage(tag, checker.currentVersion)),
          actions: dialogActions([
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                launchUrl(Uri.parse(releasesPageUrl));
              },
              child: Text(l10n.goToDownload),
            ),
          ]),
        );
      },
    );
  } catch (e) {
    if (userTriggered) {
      SnackBarUtil.showError('${l10n.checkUpdateFailed}: \n$e');
    } else {
      AppLogger.w('自动检查更新失败', error: e);
    }
  }
}

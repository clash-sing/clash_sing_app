import 'dart:async';

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_updater.dart';
import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:clash_sing_app/src/ui/widgets/app_update_dialog.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 执行一次更新检查并按 [userTriggered] 呈现结果:
/// - 发现新版本:两种模式都弹对话框。安卓和 Windows 上在 App 内下载安装(见 [AppUpdateDialog]),
///   macOS、Linux 上引导前往下载页(见 [LatestRelease.downloadPageUrl]);
/// - 用户触发且已是最新:SnackBar 提示;
/// - 用户触发且检查失败:SnackBar 错误提示;
/// - 静默模式(启动自动检查)失败:仅记日志,不打扰用户。
///
/// 供设置页「检查更新」与启动时自动检查两个入口共用。拿到了最新版本号返回 true（不论有没有
/// 新版本），读不到、或有新版本却因页面已关掉没能提醒时返回 false：启动时的自动检查据此记下今天已经检查过。
///
/// [onFound] 在弹出「发现新版本」之前调用：检查到这里就做完了，返回则要等对话框关掉。
Future<bool> checkForUpdatesAndNotify(
  BuildContext context, {
  required bool userTriggered,
  VoidCallback? onFound,
}) async {
  // l10n 与错误文案在 await 之前取好,避免跨 async gap 使用 context
  final l10n = S.of(context);
  final checker = UpdateChecker.instance;
  final isWindows = defaultTargetPlatform == TargetPlatform.windows;
  final inApp = !isDesktopPlatform || isWindows;
  try {
    final latest = await checker.fetchLatestRelease();
    final tag = latest.tag;
    final downloadUrl = latest.downloadPageUrl(l10n.localeName);
    final hasUpdate = compareVersions(stripTagPrefix(tag), checker.currentVersion) > 0;
    if (!hasUpdate) {
      // 装好新版本以后，上次下载的安装包用不到了
      if (inApp) unawaited(AppUpdater.instance.clearDownloads().catchError((_) {}));
      if (userTriggered) {
        SnackBarUtil.showSuccess(l10n.alreadyLatest);
      }
      return true;
    }
    // 有新版本但没提醒到：不算检查过，下次启动再查
    if (!context.mounted) return false;
    onFound?.call();
    if (!inApp) {
      final download = await showConfirmSheet(
        context,
        title: l10n.updateAvailableTitle,
        // 当前版本号不带 v：新版本号也去掉 tag 开头的 v，两个写法一样
        message: l10n.updateAvailableMessage(stripTagPrefix(tag), checker.currentVersion),
        confirmLabel: l10n.goToDownload,
        cancelLabel: l10n.cancel,
      );
      if (download) unawaited(launchUrl(Uri.parse(downloadUrl)));
      return true;
    }
    Widget dialog(BuildContext _) => AppUpdateDialog(
      tag: tag,
      message: l10n.updateAvailableMessage(isWindows ? stripTagPrefix(tag) : tag, checker.currentVersion),
      downloadUrl: downloadUrl,
    );
    // 点旁边不关：下载到一半时误碰会把下载停掉
    if (isWindows) {
      await showDesktopDialog<void>(context, barrierDismissible: false, builder: dialog);
    } else {
      await showDialog<void>(context: context, barrierDismissible: false, builder: dialog);
    }
    return true;
  } catch (e) {
    if (userTriggered) {
      SnackBarUtil.showError('${l10n.checkUpdateFailed}: \n$e');
    } else {
      AppLogger.w('自动检查更新失败', error: e);
    }
    return false;
  }
}

import 'dart:async';

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/qr_code_view.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_scroll_text.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 执行一次更新检查并按 [userTriggered] 呈现结果:
/// - 发现新版本:两种模式都弹对话框,引导前往下载页(见 [LatestRelease.downloadPageUrl]);
/// - 用户触发且已是最新:SnackBar 提示;
/// - 用户触发且检查失败:SnackBar 错误提示;
/// - 静默模式(启动自动检查)失败:仅记日志,不打扰用户。
///
/// 电视上发现新版本时换成电视的对话框(见 [_TvUpdateDialog]):写版本号、放下载页的二维码,
/// 只有一颗「知道了」。
///
/// 供设置页「检查更新」与启动时自动检查两个入口共用。拿到了最新版本号返回 true（不论有没有
/// 新版本），读不到、或有新版本却因页面已关掉没能提醒时返回 false：启动时的自动检查据此记下今天已经检查过。
Future<bool> checkForUpdatesAndNotify(BuildContext context, {required bool userTriggered}) async {
  // l10n 与错误文案在 await 之前取好,避免跨 async gap 使用 context
  final l10n = S.of(context);
  final checker = UpdateChecker.instance;
  try {
    final latest = await checker.fetchLatestRelease();
    final tag = latest.tag;
    final downloadUrl = latest.downloadPageUrl(l10n.localeName);
    final hasUpdate = compareVersions(stripTagPrefix(tag), checker.currentVersion) > 0;
    if (!hasUpdate) {
      if (userTriggered) {
        SnackBarUtil.showSuccess(l10n.alreadyLatest);
      }
      return true;
    }
    // 有新版本但没提醒到：不算检查过，下次启动再查
    if (!context.mounted) return false;
    if (isDesktopPlatform) {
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
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        if (TvDetectService.instance.isTv) {
          return _TvUpdateDialog(
            message: l10n.updateAvailableMessage(tag, checker.currentVersion),
            downloadUrl: downloadUrl,
          );
        }
        return AlertDialog(
          title: Text(l10n.updateAvailableTitle),
          content: Text(l10n.updateAvailableMessage(tag, checker.currentVersion)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                launchUrl(Uri.parse(downloadUrl));
              },
              child: Text(l10n.goToDownload),
            ),
          ],
        );
      },
    );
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

/// 电视上的「发现新版本」：下载、安装要在手机或电脑上做（很多电视盒子没有浏览器），所以不放
/// 「前往下载」，放下载页的二维码；下面一行「知道了」，打开时就拿着焦点（遥控器按确认键就关掉）。
class _TvUpdateDialog extends StatelessWidget {
  const _TvUpdateDialog({required this.message, required this.downloadUrl});

  /// 新旧版本号那句话。
  final String message;

  /// 二维码的内容：下载页地址。
  final String downloadUrl;

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    return AlertDialog(
      title: Text(l10n.updateAvailableTitle),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TvScrollText(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(message, style: TextStyle(fontSize: TvStyle.body, height: 1.5, color: tone.ink)),
                          const SizedBox(height: 12),
                          Text(
                            l10n.tvUpdateScanTip,
                            style: TextStyle(fontSize: TvStyle.body, height: 1.5, color: tone.ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  // 纯白底黑模块：跟随主题配色会扫不出（见 QrCodeView 的说明）
                  QrCodeView(data: downloadUrl, size: 160),
                ],
              ),
            ),
            const SizedBox(height: TvStyle.gap),
            TvTileColumn(
              tiles: [
                (r) => TvListItem(
                  autofocus: true,
                  radius: r,
                  title: Text(l10n.tvUpdateGotIt),
                  onActivate: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

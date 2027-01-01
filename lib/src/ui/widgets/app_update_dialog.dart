import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_updater.dart';
import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/widgets/admin_prompt_waiting.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/ui/widgets/qr_code_view.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_scroll_text.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

enum _Phase {
  /// 发现新版本，等用户点「更新」
  ask,
  downloading,

  /// 下载好了，系统还不允许这个 App 安装应用
  allowInstall,

  /// 下载好了，可以安装
  ready,

  /// Windows：安装程序启动了，在等管理员确认
  installing,

  /// 哪一步没有成功：引导去下载页
  failed,
}

/// 安卓和 Windows 的「发现新版本」：点「更新」后在 App 内下载，下载好了打开系统的安装界面；
/// Windows 上启动安装程序，管理员确认通过后 App 退出，装好再打开。
///
/// 哪一步没有成功，手机上给「前往下载」，电视上放下载页的二维码（很多电视盒子没有浏览器）；
/// 没有下载成功时还能「重试」，从断开的地方接着下。
/// 点「取消」或按返回键关掉对话框，下载也停下。
class AppUpdateDialog extends StatefulWidget {
  const AppUpdateDialog({super.key, required this.tag, required this.message, required this.downloadUrl});

  /// 新版本的 tag。
  final String tag;

  /// 新旧版本号那句话。
  final String message;

  /// 下载页地址。
  final String downloadUrl;

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> with WidgetsBindingObserver {
  final CancelToken _cancelToken = CancelToken();
  _Phase _phase = _Phase.ask;
  File? _apk;

  /// 没有完成的那一次出的错
  Object? _error;

  /// 已下载和总共的字节数；还没开始收到安装包时为 null
  (int, int)? _progress;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _doublePress?.cancel();
    _cancelToken.cancel();
    // 断开以后没有装，对话框关掉了
    _disconnected?.add(const VpnStartRequested());
    super.dispose();
  }

  /// 开始下载后的半秒：连按两下「更新」时，第二下会落在换上来的「取消」上，不算
  Timer? _doublePress;

  /// 这一次下载期间 App 是否到过后台
  bool _leftApp = false;

  /// 等回到前台；没有在等时为 null
  Completer<void>? _resumed;

  bool get _inForeground => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed => true,
    _ => false,
  };

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _leftApp = true;
    if (state != AppLifecycleState.resumed) return;
    _resumed?.complete();
    _resumed = null;
    // 从系统的设置页回来：已经允许了就接着装
    if (_phase == _Phase.allowInstall) _install();
  }

  Future<void> _download() async {
    _doublePress = Timer(const Duration(milliseconds: 500), () {});
    setState(() {
      _phase = _Phase.downloading;
      // 重试时不显示上一次的进度
      _progress = null;
    });
    while (_apk == null) {
      _leftApp = false;
      try {
        _apk = await AppUpdater.instance.download(
          widget.tag,
          onProgress: (received, total) {
            if (mounted) setState(() => _progress = (received, total));
          },
          cancelToken: _cancelToken,
        );
      } catch (e) {
        if (!mounted || !_leftApp) return _fail(e);
        // App 在后台时系统会断开它的网络：不算失败，回到前台接着下
        if (!_inForeground) await (_resumed = Completer<void>()).future;
      }
      if (!mounted) return;
    }
    setState(() => _phase = _Phase.ready);
    // App 在后台时系统不让打开安装界面：停在「安装」，等用户回来点
    if (_inForeground) await _install();
  }

  Future<void> _install() async {
    if (_disconnecting) return;
    try {
      final allowed = await AppUpdater.instance.canInstall();
      if (!mounted) return;
      if (!allowed) return setState(() => _phase = _Phase.allowInstall);
      setState(() => _phase = isDesktopPlatform ? _Phase.installing : _Phase.ready);
      if (!isDesktopPlatform) {
        await _disconnect();
        // 等断开的时候 App 到了后台：停在「安装」，等用户回来点
        if (!mounted || !_inForeground) return;
      } else {
        final l10n = S.of(context);
        _announce(
          '${l10n.updateInstalling(stripTagPrefix(widget.tag))}\n${_installNote(l10n)}\n${l10n.adminPromptWaiting}',
        );
      }
      await AppUpdater.instance.install(_apk!);
      // Windows 上走到这里而 App 还在，是没有通过管理员确认：可以再点一次「安装」
      if (mounted) setState(() => _phase = _Phase.ready);
    } catch (e) {
      // Windows 上启动不了，多半是安装包没了或变了（没有代码签名，安全软件会隔离它）：重新下载有用
      if (isDesktopPlatform) _apk = null;
      _fail(e);
    }
  }

  bool _disconnecting = false;

  /// 为了安装断开过连接时不为空：没有装就关掉对话框时，用它重新连上
  VpnBloc? _disconnected;

  /// 安卓：连着的时候 App 被新版本覆盖，系统有时会一直拦住它收到的数据，重启手机才恢复
  /// （安卓系统的缺陷），所以先断开再安装。
  Future<void> _disconnect() async {
    final vpn = context.read<VpnBloc>();
    if (vpn.state.proxyState is ProxyStopped) return;
    _disconnecting = true;
    final stopped = vpn.stream.firstWhere((s) => s.proxyState is ProxyStopped);
    vpn.add(const VpnStopRequested());
    // 没有断开成也接着装：装好以后多半能用
    await stopped.timeout(const Duration(seconds: 5), onTimeout: () => vpn.state);
    _disconnecting = false;
    // 等的时候对话框关掉了：不装了，重新连上
    mounted ? _disconnected = vpn : vpn.add(const VpnStartRequested());
  }

  Future<void> _openInstallSettings() async {
    try {
      await AppUpdater.instance.openInstallSettings();
    } catch (e) {
      _fail(e);
    }
  }

  void _fail(Object error) {
    if (!mounted) return;
    AppLogger.w('App 内更新没有完成', error: error);
    setState(() {
      _phase = _Phase.failed;
      _error = error;
    });
    if (isDesktopPlatform) {
      final l10n = S.of(context);
      _announce('${l10n.updateFailedTitle}\n${_failedMessage(l10n)}');
    }
  }

  /// Windows：认得出原因的先写原因，再写怎么办
  String _failedMessage(S l10n) {
    final reason = switch (_error) {
      // 对方有回应、只是没有这个文件的，不是中断
      DioException(:final type) when type != DioExceptionType.badResponse => l10n.updateFailedInterrupted,
      // 收到一半断开的
      HttpException() || SocketException() => l10n.updateFailedInterrupted,
      PackageMismatchException() => l10n.updateFailedMismatch,
      // 5 是 Windows 的「拒绝访问」
      PathAccessException() || ProcessException(errorCode: 5) => l10n.updateFailedNoPermission,
      _ => null,
    };
    return [?reason, l10n.updateFailedMessageWindows].join('\n');
  }

  /// 安装时 App 会怎样
  String _installNote(S l10n) => switch (isDesktopPlatform) {
    false => l10n.updateInstallNote,
    true when SettingsStorage().keepProxyOnExit => l10n.updateInstallNoteKeepProxy,
    true => l10n.updateInstallNoteWindows,
  };

  /// 标题和说明原地换掉，读屏只会读到落了焦点的键（没有键时什么都不读），所以另外播报。
  void _announce(String text) => announceInDialog(context, text);

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    final isTv = TvDetectService.instance.isTv;
    final cancel = (l10n.cancel, _close);
    final installNote = _installNote(l10n);
    // 桌面的说明里当前版本号不带 v，标题里的新版本号写法一样
    final version = isDesktopPlatform ? stripTagPrefix(widget.tag) : widget.tag;
    // 安装包还在的，是设置页或安装界面打不开，重新下载没有用
    final retry = _apk == null ? (l10n.retry, _download) : null;
    // 每一步的标题、说明、按钮（主动作在前）
    final (String title, String message, List<(String, VoidCallback)> actions) = switch (_phase) {
      _Phase.ask => (
        l10n.updateAvailableTitle,
        // 电脑上点「更新」以后可能很快就装好了：App 会关、连接会断，点之前就写
        isDesktopPlatform ? '${widget.message}\n$installNote' : widget.message,
        [(l10n.updateNow, _download), cancel],
      ),
      _Phase.downloading => (
        l10n.updateDownloading(version),
        installNote,
        [
          (
            l10n.cancel,
            () {
              if (!_doublePress!.isActive) _close();
            },
          ),
        ],
      ),
      _Phase.allowInstall => (
        l10n.updateAllowInstallTitle,
        l10n.updateAllowInstallMessage,
        [(l10n.goToSettings, _openInstallSettings), cancel],
      ),
      _Phase.ready => (l10n.updateReady(version), installNote, [(l10n.updateInstall, _install), cancel]),
      _Phase.installing => (l10n.updateInstalling(version), '', []),
      _Phase.failed when isTv => (l10n.updateFailedTitle, l10n.tvUpdateScanTip, [?retry, (l10n.tvUpdateGotIt, _close)]),
      _Phase.failed => (
        l10n.updateFailedTitle,
        isDesktopPlatform ? _failedMessage(l10n) : l10n.updateFailedMessage,
        [
          ?retry,
          (
            l10n.goToDownload,
            () {
              _close();
              launchUrl(Uri.parse(widget.downloadUrl));
            },
          ),
          cancel,
        ],
      ),
    };
    final progress = _phase == _Phase.downloading ? _DownloadProgress(_progress, isTv: isTv) : null;
    if (isTv) {
      return _TvFrame(
        title: title,
        message: message,
        progress: progress,
        qrData: _phase == _Phase.failed ? widget.downloadUrl : null,
        actions: actions,
      );
    }
    if (isDesktopPlatform) {
      if (_phase == _Phase.installing) return _installingPanel(title, installNote, l10n.adminPromptWaiting);
      final panel = DesktopPanel(
        name: 'app-update',
        maxWidth: 400,
        title: title,
        message: message,
        content: progress == null ? null : Padding(padding: const EdgeInsets.only(top: 14), child: progress),
        // 每一步都从头建这一排键：焦点落在新一步的主动作上
        key: ValueKey(_phase),
        actions: [
          for (final (i, (label, onPressed)) in actions.indexed.toList().reversed)
            DesktopPanelButton(
              label: label,
              primary: i == 0 && _phase != _Phase.downloading,
              autofocus: i == 0,
              onTap: onPressed,
            ),
        ],
      );
      // 点旁边不关的对话框，系统不处理 Esc
      return CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
        child: panel,
      );
    }
    final tone = AppTone.of(context);
    return AlertDialog(
      scrollable: true,
      // 和底部面板的标题一样大
      title: Text(title, style: const TextStyle(fontSize: AppType.s16)),
      // 宽度固定：换到下一步时对话框不忽宽忽窄（窄屏上占满能占的宽度）
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (progress != null) ...[progress, const SizedBox(height: 16)],
            Text(message),
          ],
        ),
      ),
      actions: [
        // 主动作是实底的胶囊。下载中只有「取消」，不是要人去点的，照旧没有底
        for (final (i, (label, onPressed)) in actions.indexed.toList().reversed)
          if (i == 0 && _phase != _Phase.downloading)
            Capsule(
              size: CapsuleSize.header,
              color: tone.sel,
              onTap: onPressed,
              child: CapsuleLabel(label, size: CapsuleSize.header, color: tone.onSel),
            )
          else
            TextButton(onPressed: onPressed, child: Text(label)),
      ],
    );
  }
}

/// Windows 上等管理员确认：安装程序已经启动，关掉对话框也停不下它，所以没有键，Esc 也不处理。
Widget _installingPanel(String title, String message, String waiting) => DesktopPanel(
  name: 'app-update',
  maxWidth: 400,
  title: title,
  message: message,
  content: AdminPromptWaiting(waiting),
);

/// 进度条，下面写「已下载 / 总共」。还没开始收到安装包时进度条来回走，下面空着一行。
class _DownloadProgress extends StatelessWidget {
  const _DownloadProgress(this.progress, {required this.isTv});

  final (int, int)? progress;
  final bool isTv;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final (received, total) = progress ?? (0, 0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: total > 0 ? received / total : null,
          minHeight: isTv ? 8 : 4,
          borderRadius: BorderRadius.circular(4),
        ),
        const SizedBox(height: 8),
        Text(
          total > 0 ? '${BytesFormat.format(received, decimals: 1)} / ${BytesFormat.format(total, decimals: 1)}' : '',
          style: TextStyle(
            fontSize: isTv ? TvStyle.label : 12,
            height: 1.5,
            color: tone.mut,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// 电视上的样子：文字放不下时自己滚动，按钮是下面的一组拼块，第一颗打开时就拿着焦点。
class _TvFrame extends StatelessWidget {
  const _TvFrame({
    required this.title,
    required this.message,
    required this.progress,
    required this.qrData,
    required this.actions,
  });

  final String title;
  final String message;
  final Widget? progress;
  final String? qrData;
  final List<(String, VoidCallback)> actions;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (progress != null) ...[progress!, const SizedBox(height: 12)],
            Flexible(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TvScrollText(
                      child: Text(
                        message,
                        style: TextStyle(fontSize: TvStyle.body, height: 1.5, color: tone.ink),
                      ),
                    ),
                  ),
                  if (qrData != null) ...[
                    const SizedBox(width: 20),
                    // 纯白底黑模块：跟随主题配色会扫不出（见 QrCodeView 的说明）
                    QrCodeView(data: qrData!, size: 160),
                  ],
                ],
              ),
            ),
            const SizedBox(height: TvStyle.gap),
            TvTileColumn(
              tiles: [
                for (final (i, (label, onActivate)) in actions.indexed)
                  (r) => TvListItem(autofocus: i == 0, radius: r, title: Text(label), onActivate: onActivate),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

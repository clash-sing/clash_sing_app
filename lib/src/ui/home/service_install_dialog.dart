import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/admin_prompt_waiting.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:material_ui/material_ui.dart';

/// Windows 上没有检测到系统服务时问装不装（启动时和连接前各问一次），点「安装服务」才装。
///
/// 安装要等管理员权限的确认（UAC），等的时候对话框保持打开、写着在装；装好了自己关掉，
/// 没装上（在权限确认上点了否、安装失败）时说清没有它就连不上，可以当场「重试」（再装一次），
/// 或者点「关闭」关掉。[install] 返回装没装上。
///
/// 同一时刻只开一个：已经开着一个时（例如启动时弹的还没关，连接前又问一次）不再叠一层，
/// 返回开着的那一个的 Future，调用方等它关掉再往下走。
Future<void> showServiceInstallDialog(BuildContext context, {required Future<bool> Function() install}) {
  final showing = _showing;
  if (showing != null) return showing;
  late final Future<void> future;
  var settled = false;
  void release({required bool popped}) {
    if (!settled) {
      settled = true;
      // 所在的 Navigator 被拆掉时对话框没有 pop、showDesktopDialog 的 finally 不会跑，这里补扣回去
      if (!popped && DesktopDialogRoute.open.value > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (DesktopDialogRoute.open.value > 0) DesktopDialogRoute.open.value--;
        });
      }
    }
    if (identical(_showing, future)) _showing = null;
  }

  future = showDesktopDialog<void>(
    context,
    // 装的过程中误点外面关掉，就看不到结果了
    barrierDismissible: false,
    // 所在的 Navigator 被拆掉时对话框没有 pop、Future 不会结束，也要放开
    builder: (_) => _ServiceInstallDialog(install: install, onDispose: () => release(popped: false)),
  );
  _showing = future;
  future.whenComplete(() => release(popped: true));
  return future;
}

/// 正在显示的安装对话框；关掉以后清空。
Future<void>? _showing;

enum _Step { ask, installing, failed }

class _ServiceInstallDialog extends StatefulWidget {
  const _ServiceInstallDialog({required this.install, required this.onDispose});

  final Future<bool> Function() install;
  final VoidCallback onDispose;

  @override
  State<_ServiceInstallDialog> createState() => _ServiceInstallDialogState();
}

class _ServiceInstallDialogState extends State<_ServiceInstallDialog> {
  var _step = _Step.ask;

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  Future<void> _install() async {
    setState(() => _step = _Step.installing);
    var ok = false;
    try {
      ok = await widget.install();
    } catch (e) {
      AppLogger.w('安装系统服务异常: $e');
    }
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _step = _Step.failed);
      // 标题和说明原地换掉，读屏不会自己读：不播报的话只听得到按钮，不知道没装上的后果
      final s = S.of(context);
      announceInDialog(context, '${s.serviceInstallFailedTitle}\n${s.serviceInstallFailed}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final tone = AppTone.of(context);
    return DesktopPanel(
      name: 'service-install',
      maxWidth: 400,
      title: switch (_step) {
        _Step.ask => s.serviceNotInstalledTitle,
        _Step.installing => s.serviceInstallingTitle,
        _Step.failed => s.serviceInstallFailedTitle,
      },
      message: _step == _Step.ask ? s.serviceNotInstalledMessage : null,
      content: switch (_step) {
        _Step.ask => null,
        _Step.installing => AdminPromptWaiting(s.adminPromptWaiting, title: s.serviceInstallingTitle),
        _Step.failed => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(s.serviceInstallFailed, style: TextStyle(fontSize: 13, height: 1.5, color: tone.mut)),
        ),
      },
      actions: [
        if (_step == _Step.ask) ...[
          DesktopPanelButton(
            key: const ValueKey('panel-cancel'),
            label: s.serviceInstallLater,
            onTap: () => Navigator.of(context).pop(),
          ),
          DesktopPanelButton(
            key: const ValueKey('panel-ok'),
            label: s.serviceInstallNow,
            primary: true,
            autofocus: true,
            onTap: _install,
          ),
        ],
        if (_step == _Step.failed) ...[
          DesktopPanelButton(
            key: const ValueKey('panel-cancel'),
            label: s.close,
            onTap: () => Navigator.of(context).pop(),
          ),
          DesktopPanelButton(
            key: const ValueKey('panel-ok'),
            label: s.retry,
            primary: true,
            autofocus: true,
            onTap: _install,
          ),
        ],
      ],
    );
  }
}

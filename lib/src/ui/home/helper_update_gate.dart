import 'dart:io' as io;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show navigatorKey;
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 连接前置门：检测 helper 是否有待生效更新（磁盘 `.old` 残留且运行中服务
/// 仍挂在旧版上），命中则弹对话框引导用户经 UAC 重启系统服务使新版生效。
///
/// **调用方在返回后继续原连接流程**——无论是否重启、重启成败，都不阻断
/// 连接：跳过 / UAC 拒绝 / 重启失败一律降级用旧版服务完成本次连接，
/// 下次连接时检测仍会命中（`.old` 未被清理）再问一次，零持久化状态。
/// 仅 Windows 平台生效，其余平台直接返回。
///
/// 本函数**不接收调用点 context**：检测（status CLI 子进程）存在异步间隙，
/// 间隙里调用点 element 可能失活——对话框改用 root navigator 的
/// [navigatorKey] context，服务状态刷新走 get_it，均不依赖调用点存活。
Future<void> ensureHelperUpdated({bool Function()? isWindows, Future<void> Function()? beforePrompt}) async {
  // 平台判定可注入（默认真实平台）：测试注入 true 才能在非 Windows 宿主
  // 驱动对话框流程（与 ExitProxyService 的 isWindows 注入同模式）；
  // 此前测试在 macOS 上被首行短路静默跳过全部断言
  if (!(isWindows?.call() ?? io.Platform.isWindows)) return;
  final FlutterSingBox singBox;
  try {
    singBox = sl<FlutterSingBox>();
  } catch (e) {
    AppLogger.w('helper 更新门获取 FlutterSingBox 失败: $e');
    return;
  }
  bool pending;
  try {
    pending = await singBox.hasPendingHelperUpdate();
  } catch (e) {
    // 检测失败按无更新处理，不打扰用户
    AppLogger.w('检测待生效 helper 更新失败: $e');
    return;
  }
  if (!pending) return;

  // 对话框必须用 root navigator 的 context：调用点 element 可能在检测的
  // 异步间隙中失活。barrier 不可点关——重启进行中误关会让用户失去反馈
  final BuildContext? dialogContext = navigatorKey.currentContext;
  if (dialogContext == null || !dialogContext.mounted) return;

  // true = 走完重启流程（成败都算，服务状态可能已变化）；false/null = 跳过
  // 要弹对话框了：窗口收在托盘里的话先叫出来，否则对话框弹在看不见的窗口里
  await beforePrompt?.call();
  if (!dialogContext.mounted) return;
  final bool? restarted = await showDesktopDialog<bool>(
    dialogContext,
    barrierDismissible: false,
    builder: (dialogContext) => _HelperUpdateDialog(
      onRestart: () => singBox.restartService(),
    ),
  );
  if (restarted != true) return;
  try {
    // 服务状态经历了 running→stopped→running，刷新 cubit 避免 UI 状态滞后
    sl<WindowsServiceCubit>().refresh();
  } catch (e) {
    AppLogger.w('刷新 WindowsServiceCubit 失败: $e');
  }
}

/// helper 更新重启对话框：确认态（立即重启 / 本次跳过）→ 点「立即重启」后
/// **保持打开**切换等待态（按钮消失、文案换为重启中，UAC 与服务重启窗口期
/// 内给用户明确反馈）→ 重启完成（成败都）自动关闭。
class _HelperUpdateDialog extends StatefulWidget {
  const _HelperUpdateDialog({required this.onRestart});

  /// 重启动作（含 UAC 与两段式轮询），返回成败；由 gate 注入便于测试。
  final Future<bool> Function() onRestart;

  @override
  State<_HelperUpdateDialog> createState() => _HelperUpdateDialogState();
}

class _HelperUpdateDialogState extends State<_HelperUpdateDialog> {
  bool _restarting = false;

  Future<void> _restart() async {
    setState(() => _restarting = true);
    bool ok = false;
    try {
      ok = await widget.onRestart();
    } catch (e) {
      AppLogger.w('helper 服务重启异常，本次连接降级用旧版: $e');
    }
    AppLogger.i('helper 服务重启${ok ? '成功，新版已生效' : '失败，本次连接降级用旧版'}');
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return DesktopPanel(
      name: 'helper',
      maxWidth: 400,
      title: s.helperUpdateDialogTitle,
      message: _restarting ? null : s.helperUpdateDialogMessage,
      content: _restarting
          ? Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Row(
                children: [
                  const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Flexible(child: Text(s.helperUpdateRestarting, style: const TextStyle(fontSize: 13, height: 1.5))),
                ],
              ),
            )
          : null,
      actions: [
        if (!_restarting) ...[
          DesktopPanelButton(
            key: const ValueKey('panel-cancel'),
            label: s.helperUpdateSkip,
            onTap: () => Navigator.of(context).pop(false),
          ),
          DesktopPanelButton(
            key: const ValueKey('panel-ok'),
            label: s.helperUpdateRestartNow,
            primary: true,
            autofocus: true,
            onTap: _restart,
          ),
        ],
      ],
    );
  }
}

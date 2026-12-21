import 'dart:io' as io;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show navigatorKey;
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/ui/home/service_install_dialog.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 连接前置门：检测 Windows 系统服务是否被手动停止（如经 services.msc），
/// 命中则弹对话框引导用户经 UAC 重新启动服务；没有检测到服务时问装不装。
///
/// **调用方在返回后继续原连接流程**——无论是否启动、启动成败，都不阻断
/// 连接：取消 / UAC 拒绝 / 启动失败一律放行，随后的连接请求失败将按现状
/// 弹错误提示（最坏情况退回现状行为）。仅 Windows 平台生效，其余平台直接
/// 返回。
///
/// 状态每次现查（status CLI 子进程，无需提权），不复用 WindowsServiceCubit
/// 的缓存——用户可能在 App 运行期间随时经系统服务管理器停止服务。
///
/// 本函数**不接收调用点 context**：检测（status CLI 子进程）存在异步间隙，
/// 间隙里调用点 element 可能失活——对话框改用 root navigator 的
/// [navigatorKey] context，服务状态刷新走 get_it，均不依赖调用点存活。
Future<void> ensureServiceRunning({bool Function()? isWindows, Future<void> Function()? beforePrompt}) async {
  // 平台判定可注入（默认真实平台）：测试注入 true 才能在非 Windows 宿主
  // 驱动对话框流程（与 ExitProxyService 的 isWindows 注入同模式）；
  // 此前测试在 macOS 上被首行短路静默跳过全部断言
  if (!(isWindows?.call() ?? io.Platform.isWindows)) return;
  final FlutterSingBox singBox;
  try {
    singBox = sl<FlutterSingBox>();
  } catch (e) {
    AppLogger.w('服务运行门获取 FlutterSingBox 失败: $e');
    return;
  }
  WindowsServiceStatus status;
  try {
    status = await singBox.queryServiceStatus();
  } catch (e) {
    // 检测失败按服务可用处理，不打扰用户（连接自身会给出真实反馈）
    AppLogger.w('检测系统服务运行状态失败: $e');
    return;
  }
  // stopped 弹恢复引导，notInstalled 问装不装（启动时那一次点了「以后再说」或没装上，
  // 连接前还能装）；unknown/error 检测不可信——放行交由连接结果说话
  if (status != WindowsServiceStatus.stopped && status != WindowsServiceStatus.notInstalled) return;

  // 对话框必须用 root navigator 的 context：调用点 element 可能在检测的
  // 异步间隙中失活。barrier 不可点关——启动进行中误关会让用户失去反馈
  final BuildContext? dialogContext = navigatorKey.currentContext;
  if (dialogContext == null || !dialogContext.mounted) return;

  if (status == WindowsServiceStatus.notInstalled) {
    await beforePrompt?.call();
    if (!dialogContext.mounted) return;
    // 装上以后 install 自己会刷新 WindowsServiceCubit
    final WindowsServiceCubit cubit;
    try {
      cubit = sl<WindowsServiceCubit>();
    } catch (e) {
      AppLogger.w('服务运行门获取 WindowsServiceCubit 失败: $e');
      return;
    }
    await showServiceInstallDialog(dialogContext, install: cubit.install);
    return;
  }

  // true = 走完启动流程（成败都算，服务状态可能已变化）；false/null = 取消
  // 要弹对话框了：窗口收在托盘里的话先叫出来，否则对话框弹在看不见的窗口里
  await beforePrompt?.call();
  if (!dialogContext.mounted) return;
  final bool? started = await showDesktopDialog<bool>(
    dialogContext,
    barrierDismissible: false,
    builder: (dialogContext) => _ServiceRestoreDialog(
      onStart: () => singBox.startService(),
    ),
  );
  if (started != true) return;
  try {
    // 服务状态可能经历了 stopped→running，刷新 cubit 避免 UI 状态滞后
    sl<WindowsServiceCubit>().refresh();
  } catch (e) {
    AppLogger.w('刷新 WindowsServiceCubit 失败: $e');
  }
}

/// 服务恢复启动对话框：确认态（启动服务 / 取消）→ 点「启动服务」后
/// **保持打开**切换等待态（按钮消失、文案换为启动中，UAC 与服务启动轮询
/// 窗口期内给用户明确反馈）→ 启动完成（成败都）自动关闭。
class _ServiceRestoreDialog extends StatefulWidget {
  const _ServiceRestoreDialog({required this.onStart});

  /// 启动动作（含 UAC 与 running 轮询等待），返回成败；由 gate 注入便于测试。
  final Future<bool> Function() onStart;

  @override
  State<_ServiceRestoreDialog> createState() => _ServiceRestoreDialogState();
}

class _ServiceRestoreDialogState extends State<_ServiceRestoreDialog> {
  bool _starting = false;

  Future<void> _start() async {
    setState(() => _starting = true);
    bool ok = false;
    try {
      ok = await widget.onStart();
    } catch (e) {
      AppLogger.w('系统服务启动异常，本次连接将按现状失败: $e');
    }
    AppLogger.i('系统服务启动${ok ? '成功' : '失败'}');
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return DesktopPanel(
      name: 'service',
      maxWidth: 400,
      title: s.serviceRestoreDialogTitle,
      message: _starting ? null : s.serviceRestoreDialogMessage,
      content: _starting
          // 按钮收起、换成这一行：读屏要播报，不然不知道状态变了
          ? Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Row(
                  children: [
                    const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 12),
                    Flexible(child: Text(s.serviceRestoreStarting, style: const TextStyle(fontSize: 13, height: 1.5))),
                  ],
                ),
              ),
            )
          : null,
      actions: [
        if (!_starting) ...[
          DesktopPanelButton(
            key: const ValueKey('panel-cancel'),
            label: s.serviceRestoreCancel,
            onTap: () => Navigator.of(context).pop(false),
          ),
          DesktopPanelButton(
            key: const ValueKey('panel-ok'),
            label: s.serviceRestoreStartNow,
            primary: true,
            autofocus: true,
            onTap: _start,
          ),
        ],
      ],
    );
  }
}

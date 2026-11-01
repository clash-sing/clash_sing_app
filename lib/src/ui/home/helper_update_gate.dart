import 'dart:io' as io;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show navigatorKey;
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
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
Future<void> ensureHelperUpdated() async {
  if (!io.Platform.isWindows) return;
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
  // 异步间隙中失活（真机回归：showDialog 用失活 context 时
  // MaterialLocalizations 查找失效直接抛异常）
  final BuildContext? dialogContext = navigatorKey.currentContext;
  if (dialogContext == null || !dialogContext.mounted) return;

  final bool? confirmed = await showDialog<bool>(
    context: dialogContext,
    builder: (dialogContext) => AlertDialog(
      title: Text(S.of(dialogContext).helperUpdateDialogTitle),
      content: Text(S.of(dialogContext).helperUpdateDialogMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(S.of(dialogContext).helperUpdateSkip),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(S.of(dialogContext).helperUpdateRestartNow),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  // 重启成败都放行：失败降级用旧版，下次连接再问
  try {
    final ok = await singBox.restartService();
    AppLogger.i('helper 服务重启${ok ? '成功，新版已生效' : '失败，本次连接降级用旧版'}');
  } catch (e) {
    AppLogger.w('helper 服务重启异常，本次连接降级用旧版: $e');
  }
  try {
    // 服务状态经历了 running→stopped→running，刷新 cubit 避免 UI 状态滞后
    sl<WindowsServiceCubit>().refresh();
  } catch (e) {
    AppLogger.w('刷新 WindowsServiceCubit 失败: $e');
  }
}

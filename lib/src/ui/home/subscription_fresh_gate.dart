import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/subscription_auto_updater.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:material_ui/material_ui.dart';

/// 连接前置门：检查当前选中订阅是否已到自动更新周期，到期则先更新再放行。
///
/// **调用方在返回后继续原连接流程**——更新成败、超时、异常一律放行，绝不
/// 阻断连接：更新失败静默降级为用现有配置连接（错误由调度器的退避与日志
/// 兜底），最坏情况退回「不等待自动更新」的现状行为。更新期间展示
/// 「正在更新订阅…」SnackBar，结束（含超时/异常）后必收起。
///
/// 本函数**不接收调用点 context**：更新含网络异步间隙，调用点 element 可能
/// 在间隙中失活——文案经 [SnackBarUtil.messengerContext] 从全局
/// ScaffoldMessenger 读取，未挂载时跳过 SnackBar，不影响更新与放行。
Future<void> ensureSubscriptionFresh({
  Duration timeout = const Duration(seconds: 8),
  SubscriptionAutoUpdater? updater,
  ProfileEntry? Function()? selectedProfile,
}) async {
  final SubscriptionAutoUpdater autoUpdater;
  try {
    // 仅在未注入时才取 GetIt：单测完全不碰依赖容器
    autoUpdater = updater ?? sl<SubscriptionAutoUpdater>();
  } catch (e) {
    AppLogger.w('订阅新鲜度门获取调度器失败: $e');
    return;
  }

  ProfileEntry? profile;
  try {
    // 注入优先且不再回落读库（注入返回 null 即视为无选中订阅）
    profile =
        selectedProfile != null ? selectedProfile() : _readSelectedProfile();
  } catch (e) {
    AppLogger.w('读取选中订阅失败: $e');
    return;
  }
  if (profile == null) return;

  bool due;
  try {
    due = autoUpdater.isDue(profile);
  } catch (e) {
    // 到期判定异常按已到期处理有误伤风险，按未到期放行（不阻塞连接）
    AppLogger.w('订阅到期判定失败: $e');
    return;
  }
  if (!due) return;

  // 提示为 best-effort：WidgetsBinding 未初始化（如未建绑定的单测）或
  // ScaffoldMessenger 未挂载时一律跳过，绝不影响更新与连接放行
  // 屏幕上有一条带按钮的提示（例如去打开通知权限）、或电视上的权限说明：不顶掉它，这句进度就不写了
  int? shown;
  try {
    final BuildContext? ctx = SnackBarUtil.messengerContext;
    final String? message = ctx == null ? null : S.of(ctx).subscriptionUpdating;
    if (message != null && !SnackBarUtil.actionShowing && !SnackBarUtil.permissionNoticeShowing) {
      SnackBarUtil.show(message, duration: timeout);
      shown = SnackBarUtil.shownCount;
    }
  } catch (e) {
    AppLogger.w('显示订阅更新提示失败: $e', error: e);
  }
  try {
    await autoUpdater
        .updateNow(profile.id)
        .timeout(timeout, onTimeout: () => false);
  } catch (e) {
    AppLogger.w('连接前更新订阅失败: $e');
  } finally {
    // 收起同样是 best-effort，提示链路异常不得打断连接流程
    try {
      // 只收自己那一句：没写、或者这期间别处弹了别的提示，就不动
      if (shown != null) SnackBarUtil.hideIfStill(shown);
    } catch (e) {
      AppLogger.w('收起订阅更新提示失败: $e', error: e);
    }
  }
}

/// 读取当前选中订阅（未选中/已被删除均返回 null）。
ProfileEntry? _readSelectedProfile() {
  final repo = sl<ProfileRepository>();
  final id = repo.selectedProfileId;
  return id == null ? null : repo.getProfile(id);
}

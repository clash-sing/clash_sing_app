import 'dart:io' as io;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

/// Android 17（API 37）起引入的本地网络保护。
const int _android17SdkInt = 37;

typedef LocalNetworkPermissionChecker = Future<bool> Function(
  BuildContext context,
);

/// 本地网络权限检查入口：生产默认指向 [ensureLocalNetworkPermission]。
///
/// 测试替换此变量来断言连接入口的调用顺序或模拟拒绝。
LocalNetworkPermissionChecker localNetworkPermissionChecker =
    ensureLocalNetworkPermission;

/// TV Web 导入页的本地网络权限检查入口：被拒时的说明讲手机连不进导入页。
///
/// 测试替换此变量来断言导入页会申请权限。
LocalNetworkPermissionChecker webImportLocalNetworkPermissionChecker =
    (context) => ensureLocalNetworkPermission(context, forWebImport: true);

/// 申请本地网络权限并返回是否已授予（Android 17 起才有这项权限）。
///
/// Android 17 起，目标版本 37 的应用没有 `ACCESS_LOCAL_NETWORK` 时，自己的套接字
/// 不能访问本机网卡所在网段：走 `direct` 的局域网地址（路由器后台、NAS 等）和
/// 局域网里的节点都会握手超时，且没有任何报错（见 `tun_stack.dart` 的说明）。
///
/// 返回值是 best-effort，不应当作启动前置条件——调用方照常启动内核，
/// 被拒时这里只负责用 SnackBar 说明「开着 VPN 时访问不了局域网设备」并引导去设置。
/// [forWebImport] 为真时说明换成「手机可能打不开电视上的导入页」：TV Web 导入要让
/// 同一局域网的手机连进本机起的服务，和开着 VPN 访问局域网设备不是一回事。
Future<bool> ensureLocalNetworkPermission(
  BuildContext context, {
  bool forWebImport = false,
}) async {
  if (!io.Platform.isAndroid) return true;
  int? sdkInt;
  try {
    final androidInfo = await DeviceInfoPlugin().androidInfo;
    sdkInt = androidInfo.version.sdkInt;
  } catch (e) {
    // 取不到系统版本时按「不需要」处理：权限申请失败不该阻断连接
    AppLogger.w(
      '读取 Android 系统版本失败，跳过本地网络权限申请',
      tag: 'LocalNetworkPermission',
      error: e,
    );
    return true;
  }
  if (!shouldRequestLocalNetworkPermission(isAndroid: true, sdkInt: sdkInt)) {
    return true;
  }
  if (!context.mounted) return false;
  return requestLocalNetworkPermission(context, forWebImport: forWebImport);
}

/// 申请本地网络权限（不含平台与系统版本判定），被拒时给出说明。
@visibleForTesting
Future<bool> requestLocalNetworkPermission(
  BuildContext context, {
  bool forWebImport = false,
}) async {
  try {
    final status = await Permission.accessLocalNetwork.status;
    if (status.isGranted) return true;
    if (!status.isDenied) {
      // permanentlyDenied / restricted 等：系统不会再弹框，直接引导去设置
      if (!context.mounted) return false;
      _showSettingsTip(context, permanentlyDenied: true, forWebImport: forWebImport);
      return false;
    }
    final result = await Permission.accessLocalNetwork.request();
    if (!context.mounted) return false;
    if (result.isGranted) return true;
    _showSettingsTip(
      context,
      permanentlyDenied: result.isPermanentlyDenied,
      forWebImport: forWebImport,
    );
    return false;
  } catch (e) {
    // 权限申请失败不阻断连接；局域网访问失败时用户可在系统设置里补授权
    AppLogger.w('请求本地网络权限失败', tag: 'LocalNetworkPermission', error: e);
    return false;
  }
}

/// 这台设备是否需要申请本地网络权限。
///
/// 只在 Android 17 及以上需要：更早的系统没有本地网络保护，申请也没有意义；
/// 取不到系统版本时不申请，避免向系统申请一个不认识的权限。
@visibleForTesting
bool shouldRequestLocalNetworkPermission({
  required bool isAndroid,
  required int? sdkInt,
}) {
  if (!isAndroid) return false;
  return sdkInt != null && sdkInt >= _android17SdkInt;
}

void _showSettingsTip(
  BuildContext context, {
  required bool permanentlyDenied,
  required bool forWebImport,
}) {
  final l10n = S.of(context);
  // 电视上提示条不带按钮（要抢焦点才按得到），只写在电视的系统设置里怎么打开
  if (TvDetectService.instance.isTv) {
    final message = forWebImport ? l10n.tvWebImportLocalNetworkTip : l10n.tvLocalNetworkTip;
    permanentlyDenied
        ? SnackBarUtil.showError(message, context: context)
        : SnackBarUtil.show(message, context: context);
    return;
  }
  final message = switch ((forWebImport, permanentlyDenied)) {
    (true, true) => l10n.webImportPermanentlyDeniedLocalNetworkTip,
    (true, false) => l10n.webImportDeniedLocalNetworkTip,
    (false, true) => l10n.permanentlyDeniedLocalNetworkPermissionTip,
    (false, false) => l10n.deniedLocalNetworkPermissionTip,
  };
  final action = SnackBarAction(
    label: S.of(context).goToSettings,
    onPressed: () {
      openAppSettings();
    },
  );
  if (permanentlyDenied) {
    SnackBarUtil.showError(message, context: context, action: action);
  } else {
    SnackBarUtil.show(message, context: context, action: action);
  }
}

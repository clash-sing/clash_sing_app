import 'dart:io' as io;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

/// 通知权限检查器：默认指向 [ensureNotificationPermission]，测试可 override
/// 成假实现以断言调用顺序、模拟拒绝，避免在 host 上触碰
/// device_info_plus / permission_handler（host 上 `Platform.isAndroid` 为
/// false，真实实现会直接短路返回 true，测不到东西）。
final notificationPermissionProvider = Provider<Future<bool> Function(BuildContext)>(
  (ref) => ensureNotificationPermission,
);

/// 请求通知权限并返回是否已授予。
///
/// Android 13（API 33）以下与其余平台无需该权限，直接返回 true。
///
/// **返回值是 best-effort，不应当作启动前置条件**——调用方照常启动内核，
/// 被拒时这里只负责用 SnackBar 引导用户去设置。
Future<bool> ensureNotificationPermission(BuildContext context) async {
  if (io.Platform.isAndroid) {
    AndroidDeviceInfo androidInfo = await DeviceInfoPlugin().androidInfo;
    if (androidInfo.version.sdkInt >= 33 && context.mounted) {
      return await _requestNotificationPermission(context);
    }
  } else if (io.Platform.isIOS) {
    return await _requestNotificationPermission(context);
  }
  return true;
}

Future<bool> _requestNotificationPermission(BuildContext context) async {
  try {
    var status = await Permission.notification.status;
    if (status.isGranted) {
      return true;
    } else if (status.isDenied) {
      var status = await Permission.notification.request();
      if (!context.mounted) return false;
      if (status.isGranted) {
        return true;
      } else if (status.isDenied) {
        SnackBarUtil.show(
          S.of(context).deniedNotificationPermissionTip,
          action: SnackBarAction(
            label: S.of(context).ok,
            onPressed: () {
              _requestNotificationPermission(context);
            },
          ),
        );
        return false;
      } else if (status.isPermanentlyDenied) {
        SnackBarUtil.showError(
          S.of(context).permanentlyDeniedNotificationPermissionTip,
          action: SnackBarAction(
            label: S.of(context).ok,
            onPressed: () {
              openAppSettings(); // 跳转到应用设置页面
            },
          ),
        );
        return false;
      } else {
        SnackBarUtil.showError(S.of(context).permanentlyDeniedNotificationPermissionTip);
        return false;
      }
    } else if (status.isPermanentlyDenied) {
      if (!context.mounted) return false;
      SnackBarUtil.showError(
        S.of(context).permanentlyDeniedNotificationPermissionTip,
        action: SnackBarAction(
          label: S.of(context).ok,
          onPressed: () {
            openAppSettings(); // 跳转到应用设置页面
          },
        ),
      );
      return false;
    }
    return true;
  } catch (e) {
    if (!context.mounted) return false;
    SnackBarUtil.showError(
      '${S.of(context).requestNotificationPermissionError}\n${e.toString()}',
    );
    return false;
  }
}

import 'dart:io' as io;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

typedef NotificationPermissionChecker = Future<bool> Function(
  BuildContext context,
);

/// 通知权限检查入口：生产默认指向 [ensureNotificationPermission]。
///
/// 测试替换此变量以断言「先检查权限、再启动内核」的调用顺序或模拟拒绝
/// （host 上 `Platform.isAndroid` 为 false，真实实现会直接短路返回 true，
/// 拒绝路径测不到）。替换后必须还原，避免同文件后续用例串扰。
NotificationPermissionChecker notificationPermissionChecker =
    ensureNotificationPermission;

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
      return await requestNotificationPermission(context);
    }
  } else if (io.Platform.isIOS) {
    return await requestNotificationPermission(context);
  }
  return true;
}

/// 申请通知权限（不含平台与系统版本判定），被拒时给出提示。
@visibleForTesting
Future<bool> requestNotificationPermission(BuildContext context) async {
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
        if (TvDetectService.instance.isTv) {
          SnackBarUtil.showPermissionNotice(S.of(context).tvNotificationDeniedTip);
          return false;
        }
        SnackBarUtil.show(
          S.of(context).deniedNotificationPermissionTip,
          action: SnackBarAction(
            label: S.of(context).ok,
            onPressed: () {
              requestNotificationPermission(context);
            },
          ),
        );
        return false;
      } else if (status.isPermanentlyDenied) {
        if (TvDetectService.instance.isTv) {
          _showTvOffTip(context);
          return false;
        }
        SnackBarUtil.showError(
          S.of(context).permanentlyDeniedNotificationPermissionTip,
          action: SnackBarAction(
            label: S.of(context).goToSettings,
            onPressed: () {
              openAppSettings(); // 跳转到应用设置页面
            },
          ),
        );
        return false;
      } else {
        if (TvDetectService.instance.isTv) {
          _showTvOffTip(context);
          return false;
        }
        SnackBarUtil.showError(S.of(context).permanentlyDeniedNotificationPermissionTip);
        return false;
      }
    } else if (status.isPermanentlyDenied) {
      if (!context.mounted) return false;
      if (TvDetectService.instance.isTv) {
        _showTvOffTip(context);
        return false;
      }
      SnackBarUtil.showError(
        S.of(context).permanentlyDeniedNotificationPermissionTip,
        action: SnackBarAction(
          label: S.of(context).goToSettings,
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

/// 电视上通知权限关着：提示条不带按钮（要抢焦点才按得到），只写在电视的系统设置里怎么打开。
void _showTvOffTip(BuildContext context) =>
    SnackBarUtil.showPermissionNotice(S.of(context).tvNotificationOffTip, error: true);

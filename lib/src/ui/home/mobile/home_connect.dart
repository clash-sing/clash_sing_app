import 'dart:io' as io;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/ui/home/vm/home_connect_vm.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:permission_handler/permission_handler.dart';

class HomeConnect extends ConsumerWidget {
  const HomeConnect({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stateWrapper = ref.watch(stateWrapperVMProvider);
    if (!stateWrapper.hasProfile) {
      return SizedBox.shrink();
    } else {
      switch (stateWrapper.state) {
        case ProxyState.stopped:
          return _buildStopped(context, ref);
        case ProxyState.starting:
        case ProxyState.stopping:
          return _buildStartingOrStopping(context, ref, stateWrapper.state);
        case ProxyState.started:
          return _buildStarted(context, ref);
        case ProxyState.unknown:
          return Text('unknown');
      }
    }
  }

  Widget _buildStopped(BuildContext context, WidgetRef ref) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            SizedBox(height: 4),
            Row(
              children: [
                Material(
                  color: Theme.of(context).colorScheme.onSurface.withAlpha(128),
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior: Clip.antiAlias, // ⭐ 关键：让波纹不超出 Material/Card 的圆角边界
                  child: InkWell(
                    onTap: () async {
                      await _checkNotificationPermission(context);
                      ref.read(flutterSingBoxProvider).startVpn();
                    },
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(
                        Icons.power_settings_new,
                        size: 36,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        S.of(context).tapToConnect,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 8),
                      _buildIp(context, ref),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  Widget _buildStartingOrStopping(BuildContext context, WidgetRef ref, ProxyState state) {
    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.primaryContainer.withAlpha(128),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            SizedBox(height: 4),
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.power_settings_new,
                    size: 36,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state == ProxyState.starting
                            ? S.of(context).connecting
                            : S.of(context).disconnecting,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 8),
                      Text(S.of(context).pleaseWait),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  Widget _buildStarted(BuildContext context, WidgetRef ref) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            SizedBox(height: 4),
            Row(
              children: [
                Material(
                  color: Colors.green,
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior: Clip.antiAlias, // ⭐ 关键：让波纹不超出 Material/Card 的圆角边界
                  child: InkWell(
                    onTap: () {
                      ref.read(flutterSingBoxProvider).stopVpn();
                    },
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(
                        Icons.power_settings_new,
                        size: 36,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        S.of(context).connected,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 8),
                      _buildIp(context, ref),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  Widget _buildIp(BuildContext context, WidgetRef ref) {
    return ref
        .watch(homeConnectVMProvider)
        .when(
          data: (data) {
            return Row(
              children: [
                Text(data?.flag?.toString() ?? '--'),
                SizedBox(width: 4),
                Flexible(child: Text(data?.ip ?? '---.---.---.---')),
                SizedBox(width: 8),
                GestureDetector(
                  onTap: () {
                    ref.read(homeConnectVMProvider.notifier).refresh();
                  },
                  child: Icon(Icons.refresh),
                ),
              ],
            );
          },
          error: (error, stackTrace) {
            return Row(
              children: [
                Text('IP 地址获取失败'),
                SizedBox(width: 8),
                GestureDetector(
                  onTap: () {
                    ref.read(homeConnectVMProvider.notifier).refresh();
                  },
                  child: Icon(Icons.refresh),
                ),
              ],
            );
          },
          loading: () {
            return SizedBox.square(
              dimension: 14,
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                constraints: BoxConstraints(maxWidth: 14, maxHeight: 14),
              ),
            );
          },
        );
  }

  Future<bool> _checkNotificationPermission(BuildContext context) async {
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
}

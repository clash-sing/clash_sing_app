import 'dart:io' as io;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:clash_sing_app/src/ui/home/mobile/connected_status.dart';
import 'package:clash_sing_app/src/ui/home/mobile/current_profile.dart';
import 'package:clash_sing_app/src/ui/home/mobile/empty_profile_card.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_outbound.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_proxies.dart';
import 'package:clash_sing_app/src/ui/home/mobile/network_speed_chart.dart';
import 'package:clash_sing_app/src/ui/home/vm/home_page_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/profile_card.dart';
import 'package:clash_sing_app/src/ui/widgets/square_button.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

class HomePageMobile extends ConsumerStatefulWidget {
  const HomePageMobile({super.key});

  @override
  ConsumerState<HomePageMobile> createState() => _HomePageMobileState();
}

class _HomePageMobileState extends ConsumerState<HomePageMobile> {
  DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();

  Future<bool> _checkNotificationPermission() async {
    if (io.Platform.isAndroid) {
      AndroidDeviceInfo androidInfo = await deviceInfo.androidInfo;
      if (androidInfo.version.sdkInt >= 33) {
        return await _requestNotificationPermission();
      }
    } else if (io.Platform.isIOS) {
      return await _requestNotificationPermission();
    }
    return true;
  }

  Future<bool> _requestNotificationPermission() async {
    try {
      var status = await Permission.notification.status;
      if (status.isGranted) {
        return true;
      } else if (status.isDenied) {
        var status = await Permission.notification.request();
        if (!mounted) return false;
        if (status.isGranted) {
          return true;
        } else if (status.isDenied) {
          SnackBarUtil.show(
            S.of(context).deniedNotificationPermissionTip,
            action: SnackBarAction(
              label: S.of(context).ok,
              onPressed: () {
                _requestNotificationPermission();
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
        if (!mounted) return false;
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
      if (!mounted) return false;
      SnackBarUtil.showError('${S.of(context).requestNotificationPermissionError}\n${e.toString()}');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final homeState = ref.watch(homePageVMProvider);
    return Scaffold(
      // floatingActionButton: _buildActionButton(),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Row(
                    children: [
                      Text(
                        '当前订阅',
                        style: TextStyle(
                          fontSize: TextTheme.of(context).bodyLarge?.fontSize,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Expanded(child: Container()),
                      SquareButton(icon: Icons.arrow_forward, onPressed: () {}),
                    ],
                  ),
                ),
                SizedBox(height: 16.0),
                // CurrentProfile(),
                if (homeState.profile == null)
                  ...[
                    EmptyProfileCard(),
                  ]
                 else
                  ... [
                    ProfileCard(isHomePage: true, profile: homeState.profile!),
                    Divider(height: 32.0, thickness: 1.0),
                    HomeProxies(),
                    SizedBox(height: 16.0),
                    // _buildConnectedView(),
                    // SizedBox(height: 64),
                    ClashModeSwitch(),
                    SizedBox(height: 16.0),
                    HomeConnect(),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton() {
    final asyncProxyState = ref.watch(proxyStateStreamProvider);
    return FloatingActionButton(
      heroTag: 'home_fab',
      onPressed: () {
        asyncProxyState.when(
          data: (proxyState) async {
            if (proxyState == ProxyState.started) {
              await ref.read(flutterSingBoxProvider).stopVpn();
            } else if (proxyState == ProxyState.stopped || proxyState == ProxyState.stopping) {
              if (ProfileManager().getProfiles().isEmpty) {
                context.push(AppRouter.editSub);
              } else if (ProfileManager().getSelectedProfile() == null) {
                context.push(AppRouter.subs);
              } else {
                await _checkNotificationPermission();
                // await UsingConfig.create();
                await MergeSingboxConfig.merge();
                await ref.read(flutterSingBoxProvider).startVpn();
              }
            }
          },
          error: (error, stackTrace) {},
          loading: () {},
        );
      },
      child: asyncProxyState.when(
        data: (proxyState) {
          if (proxyState == ProxyState.started) {
            return const Icon(Icons.stop);
          } else if (proxyState == ProxyState.stopped || proxyState == ProxyState.stopping) {
            if (ProfileManager().getProfiles().isEmpty) {
              return const Icon(Icons.add);
            } else if (ProfileManager().getSelectedProfile() == null) {
              return const Icon(Icons.subscriptions_outlined);
            } else {
              return const Icon(Icons.play_arrow);
            }
          } else {
            return const CircularProgressIndicator();
          }
        },
        error: (error, stackTrace) {
          return const Icon(Icons.error);
        },
        loading: () {
          return const CircularProgressIndicator();
        },
      ),
    );
  }

  Widget _buildConnectedView() {
    final asyncProxyState = ref.watch(proxyStateStreamProvider);
    if (asyncProxyState.value != ProxyState.started) {
      return const SizedBox.shrink();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        HomeOutbound(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 8.0),
          child: ClashModeSwitch(),
        ),
        ConnectedStatus(),
        Padding(padding: const EdgeInsets.all(8.0), child: NetworkSpeedChart()),
      ],
    );
  }
}

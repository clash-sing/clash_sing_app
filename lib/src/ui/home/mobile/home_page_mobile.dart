import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_proxies.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:clash_sing_app/src/ui/widgets/square_button.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';

class HomePageMobile extends ConsumerStatefulWidget {
  const HomePageMobile({super.key});

  @override
  ConsumerState<HomePageMobile> createState() => _HomePageMobileState();
}

class _HomePageMobileState extends ConsumerState<HomePageMobile> {
  DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();

  @override
  Widget build(BuildContext context) {
    final stateWrapper = ref.watch(stateWrapperVMProvider);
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
                        S.of(context).activeSubscription,
                        style: TextStyle(
                          fontSize: TextTheme.of(context).bodyLarge?.fontSize,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Expanded(child: Container()),
                      SquareButton(
                        icon: Icons.arrow_forward,
                        onPressed: () {
                          context.go(AppRouter.subs);
                        },
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 16.0),
                if (!stateWrapper.hasProfile) ...[
                  _buildEmptyView(),
                ] else ...[
                  SubscriptionItem(isHomePage: true, profileId: stateWrapper.profileId),
                  if (stateWrapper.state == ProxyState.started) ...[
                    Divider(height: 32.0, thickness: 1.0),
                    HomeProxies(),
                    SizedBox(height: 16.0),
                    ClashModeSwitch(),
                  ],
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

  Widget _buildEmptyView() {
    return SizedBox(
      width: double.infinity,
      child: Card(
        clipBehavior: Clip.antiAlias, // ⭐ 关键：让波纹不超出 Card 圆角边界
        margin: EdgeInsets.zero,
        child: InkWell(
          onTap: () {
            context.push(AppRouter.editSub);
          },
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 16.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.file_open, size: 48.0),
                SizedBox(height: 8.0),
                Text(S.of(context).noSubscriptions, style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(height: 8.0),
                Text(
                  S.of(context).importSubscriptionTip,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

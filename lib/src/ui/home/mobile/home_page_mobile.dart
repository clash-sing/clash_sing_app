import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:clash_sing_app/src/ui/home/mobile/empty_profile_card.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_proxies.dart';
import 'package:clash_sing_app/src/ui/home/vm/home_page_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:clash_sing_app/src/ui/widgets/square_button.dart';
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
                // CurrentProfile(),
                if (homeState.profile == null) ...[
                  EmptyProfileCard(),
                ] else ...[
                  SubscriptionItem(isHomePage: true, profileId: homeState.profile!.id),
                  Divider(height: 32.0, thickness: 1.0),
                  if (homeState.proxyState == ProxyState.started) ...[
                    HomeProxies(),
                    SizedBox(height: 16.0),
                    ClashModeSwitch(),
                    SizedBox(height: 16.0),
                  ],
                  HomeConnect(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

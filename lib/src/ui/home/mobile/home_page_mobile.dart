import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_proxies.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:clash_sing_app/src/ui/widgets/square_button.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';

/// 本次 App 运行是否已弹过"服务未安装"提示。
///
/// top-level 可变状态：与 widget 生命周期解耦，切 tab / rebuild / 热重载都不会重弹；
/// 只有冷启动 App 才重置。属验证性临时代码。
bool _windowsServicePromptShown = false;

class HomePageMobile extends StatefulWidget {
  const HomePageMobile({super.key});

  @override
  State<HomePageMobile> createState() => _HomePageMobileState();
}

class _HomePageMobileState extends State<HomePageMobile> {
  DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();

  @override
  Widget build(BuildContext context) {
    final profileId = context.select<ProfileCubit, int>(
      (cubit) => cubit.state.profileId,
    );
    final proxyState = context.select<VpnBloc, ProxyState>(
      (bloc) => bloc.state.proxyState,
    );

    // 服务未安装时弹提示对话框（验证检测链路用）。本次运行只弹一次。
    // 状态来自 WindowsServiceCubit；加载完成后按状态触发一次弹窗副作用。
    final windowsServiceState = context.select<WindowsServiceCubit, WindowsServiceState>(
      (cubit) => cubit.state,
    );
    if (!windowsServiceState.isLoading &&
        !_windowsServicePromptShown &&
        (windowsServiceState.status == WindowsServiceStatus.notInstalled ||
            windowsServiceState.status == WindowsServiceStatus.unknown)) {
      _windowsServicePromptShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showNotInstalledDialog(windowsServiceState.status);
      });
    }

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
                        tooltip: S.of(context).subscriptionManagement,
                        onPressed: () {
                          context.go(AppRouter.subs);
                        },
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 16.0),
                if (profileId <= 0) ...[
                  _buildEmptyView(),
                ] else ...[
                  SubscriptionItem(isHomePage: true, profileId: profileId),
                  SizedBox(height: 16.0),
                  // 连接卡固定在订阅卡下面：连接前后按钮在同一个位置，
                  // 节点、代理组、模式在它下面展开
                  HomeConnect(),
                  if (proxyState is ProxyStarted) ...[
                    Divider(height: 32.0, thickness: 1.0),
                    HomeProxies(),
                    SizedBox(height: 16.0),
                    ClashModeSwitch(),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 弹出"系统服务未安装"提示对话框（验证检测链路用）。
  ///
  /// 正文末尾附带实际 [status] 枚举名，便于一眼确认检测链路返回值（验证用）。
  void _showNotInstalledDialog(WindowsServiceStatus status) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(S.of(context).serviceNotInstalledTitle),
        content: Text(
          '${S.of(context).serviceNotInstalledMessage}\n'
          '检测状态：${status.name}',
        ),
        actions: [
          TextButton(
            onPressed: () {
              context.read<WindowsServiceCubit>().install();
              Navigator.of(dialogContext).pop();
            },
            child: Text(S.of(context).ok),
          ),
        ],
      ),
      barrierDismissible: false,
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

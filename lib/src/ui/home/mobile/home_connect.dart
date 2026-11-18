import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/home/home_connect_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/ui/home/helper_update_gate.dart';
import 'package:clash_sing_app/src/ui/home/service_running_gate.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/ui/widgets/square_button.dart';
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class HomeConnect extends StatelessWidget {
  const HomeConnect({super.key});

  @override
  Widget build(BuildContext context) {
    final profileId = context.select<ProfileCubit, int>(
      (cubit) => cubit.state.profileId,
    );
    final proxyState = context.select<VpnBloc, ProxyState>(
      (bloc) => bloc.state.proxyState,
    );
    if (profileId <= 0) {
      return SizedBox.shrink();
    } else {
      switch (proxyState) {
        case ProxyStopped():
          return _buildStopped(context);
        case ProxyStarting():
        case ProxyStopping():
          return _buildStartingOrStopping(context, proxyState);
        case ProxyStarted():
          return _buildStarted(context);
      }
    }
  }

  /// 发起连接：依次过权限与三道前置门，再启动内核。
  Future<void> _connect(BuildContext context) async {
    await notificationPermissionChecker(context);
    if (!context.mounted) return;
    // helper 更新前置门：命中待生效更新则引导 UAC 重启服务，
    // 成败都放行继续连接（详见 helper_update_gate.dart）
    await ensureHelperUpdated();
    if (!context.mounted) return;
    // 服务运行前置门：服务被手动停止（如经 services.msc）则
    // 引导 UAC 重新启动，成败都放行继续连接
    // （详见 service_running_gate.dart）
    await ensureServiceRunning();
    if (!context.mounted) return;
    // 订阅新鲜度门：选中订阅已过期则先更新，最多等 8 秒，成败都继续连接
    await ensureSubscriptionFresh();
    if (!context.mounted) return;
    context.read<VpnBloc>().add(const VpnStartRequested());
  }

  Widget _buildStopped(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias, // ⭐ 关键：让波纹不超出 Card 圆角边界
      // 整张卡都是「连接」的点击区，不要求点中电源方块
      child: InkWell(
        onTap: () => _connect(context),
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            children: [
              SizedBox(height: 4),
              Row(
                children: [
                  // 主色：表示可以操作（原先的半透明灰看上去像禁用）
                  Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          S.of(context).tapToConnect,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 4),
                        _buildIp(context),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStartingOrStopping(BuildContext context, ProxyState state) {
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
                  // 进度指示器：原先是白色图标放在浅色底上，几乎看不见
                  child: SizedBox.square(
                    dimension: 36,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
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
                        state == ProxyState.starting
                            ? S.of(context).connecting
                            : S.of(context).disconnecting,
                        style: Theme.of(context).textTheme.bodyLarge
                            ?.copyWith(fontWeight: FontWeight.bold),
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

  Widget _buildStarted(BuildContext context) {
    // 主题没带 AppColors 扩展时（如单独渲染本组件的场合）退回原来的绿色
    final connectedColor =
        Theme.of(context).extension<AppColors>()?.connected ?? Colors.green;
    return Card(
      margin: EdgeInsets.zero,
      // 很淡的状态色底：一眼能看出「已连接」，不只靠方块的颜色
      color: Color.alphaBlend(
        connectedColor.withValues(alpha: 0.12),
        Theme.of(context).colorScheme.surfaceContainer,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            SizedBox(height: 4),
            Row(
              children: [
                Material(
                  color: connectedColor,
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior:
                      Clip.antiAlias, // ⭐ 关键：让波纹不超出 Material/Card 的圆角边界
                  child: InkWell(
                    onTap: () {
                      context.read<VpnBloc>().add(const VpnStopRequested());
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
                        style: Theme.of(context).textTheme.bodyLarge
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 8),
                      _buildIp(context),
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

  /// 刷新 IP 信息的按钮：图标 24dp，点击区补到 48dp，并带名称
  Widget _buildRefreshIp(BuildContext context) {
    return TapTargetPadding(
      tapTargetSize: Theme.of(context).iconTheme.size ?? 24,
      tooltip: S.of(context).refreshIp,
      onPressed: () => context.read<HomeConnectCubit>().refresh(),
      child: const Icon(Icons.refresh),
    );
  }

  Widget _buildIp(BuildContext context) {
    final ipState = context.watch<HomeConnectCubit>().state;
    if (ipState.isLoading) {
      // 加载中同样给出刷新入口：请求挂起或耗时过长时用户能主动重试
      return Row(
        children: [
          const SizedBox.square(
            dimension: 14,
            child: CupertinoActivityIndicator(radius: 7),
          ),
          _buildRefreshIp(context),
        ],
      );
    }
    if (ipState.error != null) {
      return Row(
        children: [
          Flexible(child: Text(S.of(context).ipFetchFailed)),
          _buildRefreshIp(context),
        ],
      );
    }
    final data = ipState.ipInfo;
    return Row(
      children: [
        Text(data?.flag?.toString() ?? '--'),
        SizedBox(width: 4),
        Flexible(child: Text(data?.ip ?? '---.---.---.---')),
        SizedBox(width: 8),
        _buildRefreshIp(context),
      ],
    );
  }
}

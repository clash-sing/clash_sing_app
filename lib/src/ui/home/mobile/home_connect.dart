import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/home/home_connect_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/home/helper_update_gate.dart';
import 'package:clash_sing_app/src/ui/home/service_running_gate.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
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

  Widget _buildStopped(BuildContext context) {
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
                  clipBehavior:
                      Clip.antiAlias, // ⭐ 关键：让波纹不超出 Material/Card 的圆角边界
                  child: InkWell(
                    onTap: () async {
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

  Widget _buildStartingOrStopping(
    BuildContext context,
    ProxyState state,
  ) {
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

  Widget _buildIp(BuildContext context) {
    final ipState = context.watch<HomeConnectCubit>().state;
    if (ipState.isLoading) {
      return SizedBox.square(
        dimension: 14,
        child: const CupertinoActivityIndicator(),
      );
    }
    if (ipState.error != null) {
      return Row(
        children: [
          Text('IP 地址获取失败'),
          SizedBox(width: 8),
          GestureDetector(
            onTap: () => context.read<HomeConnectCubit>().refresh(),
            child: Icon(Icons.refresh),
          ),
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
        GestureDetector(
          onTap: () => context.read<HomeConnectCubit>().refresh(),
          child: Icon(Icons.refresh),
        ),
      ],
    );
  }
}

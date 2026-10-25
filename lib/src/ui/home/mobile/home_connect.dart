import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/home/vm/home_connect_vm.dart';
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class HomeConnect extends ConsumerWidget {
  const HomeConnect({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          return _buildStopped(context, ref);
        case ProxyStarting():
        case ProxyStopping():
          return _buildStartingOrStopping(context, ref, proxyState);
        case ProxyStarted():
          return _buildStarted(context, ref);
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
                  clipBehavior:
                      Clip.antiAlias, // ⭐ 关键：让波纹不超出 Material/Card 的圆角边界
                  child: InkWell(
                    onTap: () async {
                      await notificationPermissionChecker(context);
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

  Widget _buildStartingOrStopping(
    BuildContext context,
    WidgetRef ref,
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
              child: const CupertinoActivityIndicator(),
            );
          },
        );
  }
}

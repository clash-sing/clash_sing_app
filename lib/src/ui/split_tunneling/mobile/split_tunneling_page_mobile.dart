import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/split_tunneling/split_tunneling_cubit.dart';
import 'package:clash_sing_app/src/data/models/app_package_model.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class SplitTunnelingPageMobile extends StatelessWidget {
  const SplitTunnelingPageMobile({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SplitTunnelingCubit>().state;
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).splitTunneling),
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            tooltip: S.of(context).save,
            onPressed: () {
              context.read<SplitTunnelingCubit>().save();
              // 名单只在建立 VPN 时读取一次：告诉用户已保存，以及何时生效
              SnackBarUtil.show(S.of(context).splitTunnelingSaved);
            },
          ),
        ],
        bottom: state.mode == SplitTunnelingMode.off
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(32),
                child: Expanded(
                  child: Align(
                    alignment: Alignment.center,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Row(
                        children: [
                          Text(
                            state.mode == SplitTunnelingMode.whitelist
                                ? S.of(context).whitelistDesc
                                : S.of(context).blacklistDesc,
                          ),
                          Expanded(child: Container()),
                          Text(
                            '${S.of(context).selected} ${state.selectedPackages.length}',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
      body: state.isLoading
          ? const Center(child: CircularProgressIndicator())
          : state.error != null
          ? Center(child: Text(state.error!))
          : Column(
              children: [
                _buildModeSelector(context, state),
                if (state.mode != SplitTunnelingMode.off)
                  Expanded(child: _buildAppList(context, state)),
                if (state.mode == SplitTunnelingMode.off)
                  Expanded(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.do_not_disturb_on_outlined,
                            size: 64,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 12),
                          // 用文字说明「关闭」的效果，不只放一个图标
                          Text(
                            S.of(context).splitTunnelingOffDesc,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildModeSelector(BuildContext context, SplitTunnelingState state) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
      child: Row(
        children: [
          Expanded(
            child: SegmentedButton<SplitTunnelingMode>(
              segments: [
                ButtonSegment(value: SplitTunnelingMode.off, label: Text(S.of(context).off)),
                ButtonSegment(
                  value: SplitTunnelingMode.whitelist,
                  label: Text(S.of(context).whitelist),
                ),
                ButtonSegment(
                  value: SplitTunnelingMode.blacklist,
                  label: Text(S.of(context).blacklist),
                ),
              ],
              selected: {state.mode},
              onSelectionChanged: (Set<SplitTunnelingMode> newSelection) {
                context.read<SplitTunnelingCubit>().updateMode(newSelection.first);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppList(BuildContext context, SplitTunnelingState state) {
    return ListView.builder(
      itemExtent: 72,
      itemCount: state.appList.length,
      itemBuilder: (context, index) {
        final appPackage = state.appList[index];
        final isSelected = state.selectedPackages.contains(appPackage.packageName);
        return _AppItem(
          appPackage: appPackage,
          isSelected: isSelected,
          onChanged: (value) {
            context.read<SplitTunnelingCubit>().toggleApp(appPackage.packageName);
          },
        );
      },
    );
  }
}

class _AppItem extends StatelessWidget {
  const _AppItem({required this.appPackage, required this.isSelected, required this.onChanged});

  final AppPackageModel appPackage;
  final bool isSelected;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: RepaintBoundary(child: _AppIcon(packageName: appPackage.packageName)),
      title: Text(appPackage.appName, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(appPackage.packageName, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Checkbox(value: isSelected, onChanged: onChanged),
      onTap: () => onChanged(!isSelected),
    );
  }
}

class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.packageName});

  final String packageName;

  @override
  Widget build(BuildContext context) {
    final icon = context.select<SplitTunnelingCubit, Uint8List?>(
      (cubit) => cubit.state.icons[packageName],
    );
    if (icon == null) {
      // 未请求/无图标：首帧后触发懒加载（Cubit 内部按包名去重）
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.read<SplitTunnelingCubit>().loadIcon(packageName);
        }
      });
      return const Icon(Icons.android, size: 40);
    }
    return Image.memory(
      icon,
      width: 40,
      height: 40,
      cacheWidth: 80,
      cacheHeight: 80,
      filterQuality: FilterQuality.low,
      gaplessPlayback: true,
    );
  }
}

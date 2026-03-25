import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/vm/app_package_model.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/vm/split_tunneling_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SplitTunnelingPageMobile extends ConsumerStatefulWidget {
  const SplitTunnelingPageMobile({super.key});

  @override
  ConsumerState<SplitTunnelingPageMobile> createState() => _AccessControlPageMobileState();
}

class _AccessControlPageMobileState extends ConsumerState<SplitTunnelingPageMobile> {

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(splitTunnelingVmProvider);
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).splitTunneling)),
      body: asyncState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text(error.toString())),
        data: (apps) => _buildAppList(apps),
      ),
    );
  }

  Widget _buildAppList(SplitTunnelingState state) {
    return ListView.builder(
      itemExtent: 72, // 列表项固定高度，极大减少布局计算开销
      itemCount: state.allApps.length,
      itemBuilder: (context, index) {
        final appPackage = state.allApps[index];
        return _AppItem(appPackage: appPackage);
      },
    );
  }
}

class _AppItem extends StatelessWidget {
  const _AppItem({required this.appPackage});
  final AppPackageModel appPackage;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: RepaintBoundary(
        child: _AppIcon(packageName: appPackage.packageName),
      ),
      title: Text(
        appPackage.appName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        appPackage.packageName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Checkbox(
        value: false,
        onChanged: (value) {

        },
      ),
    );
  }
}

class _AppIcon extends ConsumerWidget {
  const _AppIcon({required this.packageName});

  final String packageName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final iconAsync = ref.watch(appIconProvider(packageName));

    return iconAsync.when(
      data: (icon) => icon != null
          ? Image.memory(
              icon,
              width: 40,
              height: 40,
              cacheWidth: 80, // 稍微大一点以保证在不同 DPI 下的清晰度
              cacheHeight: 80,
              filterQuality: FilterQuality.low,
              gaplessPlayback: true,
            )
          : const Icon(Icons.android, size: 40),
      loading: () => const SizedBox(
        width: 40,
        height: 40,
      ),
      error: (_, _) => const Icon(Icons.error, size: 40),
    );
  }
}

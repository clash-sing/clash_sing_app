import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/vm/app_package_model.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/vm/split_tunneling_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:installed_apps/installed_apps.dart';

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
      itemCount: state.allApps.length,
      itemBuilder: (context, index) {
        final appPackage = state.allApps[index];
        return _buildAppItem(appPackage);
      },
    );
  }

  Widget _buildAppItem(AppPackageModel appPackage) {
    return FutureBuilder(
      future: InstalledApps.getAppInfo(appPackage.package),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return ListTile(
            leading: const SizedBox(
              width: 40,
              height: 40,
            ),
            title: Text(appPackage.name),
            subtitle: Text(appPackage.package),
          );
        }

        final appInfo = snapshot.data;
        return ListTile(
          leading: appInfo?.icon != null
              ? Image.memory(
                  appInfo!.icon!,
                  cacheWidth: 40,
                  cacheHeight: 40,
                  filterQuality: FilterQuality.low,
                  gaplessPlayback: true,
                )
              : const Icon(Icons.android, size: 40),
          title: Text(appPackage.name),
          subtitle: Text(appPackage.package),
        );
      },
    );
  }
}

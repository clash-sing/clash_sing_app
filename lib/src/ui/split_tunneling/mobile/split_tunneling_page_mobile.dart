import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/vm/split_tunneling_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:installed_apps/app_info.dart';
import 'package:installed_apps/installed_apps.dart';

class SplitTunnelingPageMobile extends ConsumerStatefulWidget {
  const SplitTunnelingPageMobile({super.key});

  @override
  ConsumerState<SplitTunnelingPageMobile> createState() => _AccessControlPageMobileState();
}

class _AccessControlPageMobileState extends ConsumerState<SplitTunnelingPageMobile> {

  static const platform = MethodChannel('com.cs.clash_sing_app_channel');

  @override
  void initState() {
    super.initState();
    // _getAllApps();
    // getApps();
  }
  Future<void> getApps() async {
    print("开始时间: ${DateTime.now()}");
    final List<dynamic> result = await platform.invokeMethod('getLauncherApps');
    print("结束时间: ${DateTime.now()}");
    print(result);
  }

  Future<void> _getAllApps() async {
    // 打印系统时间
    print("开始时间: ${DateTime.now()}");
    List<AppInfo> apps = await InstalledApps.getInstalledApps(excludeSystemApps: false,);
    print("结束时间: ${DateTime.now()}");

    for (var app in apps) {
      debugPrint("应用名称: ${app.name}(${app.packageName})"); // Use debugPrint for debug output
    }


  }
  @override
  Widget build(BuildContext context) {
    final splitTunnelingVm = ref.watch(splitTunnelingVmProvider);
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).splitTunneling)),
      body: Center(
        child: Text('Access Control'),
      ),
    );
  }
}

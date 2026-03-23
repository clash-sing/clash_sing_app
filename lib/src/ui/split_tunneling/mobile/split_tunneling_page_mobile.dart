import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:installed_apps/app_info.dart';
import 'package:installed_apps/installed_apps.dart';

class SplitTunnelingPageMobile extends ConsumerStatefulWidget {
  const SplitTunnelingPageMobile({super.key});

  @override
  ConsumerState<SplitTunnelingPageMobile> createState() => _AccessControlPageMobileState();
}

class _AccessControlPageMobileState extends ConsumerState<SplitTunnelingPageMobile> {
  @override
  void initState() {
    super.initState();
    _getAllApps();
  }

  Future<void> _getAllApps() async {
    // 打印系统时间
    debugPrint("开始时间: ${DateTime.now()}");
    List<AppInfo> apps = await InstalledApps.getInstalledApps(
      excludeSystemApps: false, // 是否包含系统应用
      withIcon: false, // 是否包含图标 (如果只需要列表，建议设为 false 以提高速度)
    );
    debugPrint("结束时间: ${DateTime.now()}");

    for (var app in apps) {
      debugPrint("应用名称: ${app.name}(${app.packageName})"); // Use debugPrint for debug output
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).splitTunneling)),
      body: Center(
        child: Text('Access Control'),
      ),
    );
  }
}

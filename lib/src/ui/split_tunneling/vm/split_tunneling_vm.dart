
import 'package:clash_sing_app/src/ui/split_tunneling/vm/app_package_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'split_tunneling_vm.g.dart';

class SplitTunnelingState {

}

@riverpod
class SplitTunnelingVm extends _$SplitTunnelingVm {
  static const platform = MethodChannel('com.cs.clash_sing_app_channel');

  @override
  Future<SplitTunnelingState> build() async {

    debugPrint("开始时间: ${DateTime.now()}");
    final List<dynamic> result = await platform.invokeMethod('getLauncherApps');
    List<AppPackageModel> apps = result.map((e) {
      final map = Map<String, dynamic>.from(e);
      return AppPackageModel.fromJson(map);
    }).toList();
    // List<AppPackageModel> apps = result.map((e) => AppPackageModel.fromJson(e)).toList();

    debugPrint("结束时间: ${DateTime.now()}");
    print(result);
    return SplitTunnelingState();
  }
}
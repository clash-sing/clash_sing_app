import 'package:clash_sing_app/src/ui/split_tunneling/vm/app_package_model.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'split_tunneling_vm.g.dart';

class SplitTunnelingState {
  final List<AppPackageModel> allApps;

  const SplitTunnelingState({required this.allApps});

  SplitTunnelingState copyWith({List<AppPackageModel>? allApps}) =>
      SplitTunnelingState(allApps: allApps ?? this.allApps);
}

@riverpod
class SplitTunnelingVm extends _$SplitTunnelingVm {
  static const platform = MethodChannel('com.cs.clash_sing_app_channel');

  @override
  Future<SplitTunnelingState> build() async {
    final List<dynamic> result = await platform.invokeMethod('getLauncherApps');
    List<AppPackageModel> apps = result.map((e) {
      final map = Map<String, dynamic>.from(e);
      return AppPackageModel.fromJson(map);
    }).toList();
    return SplitTunnelingState(allApps: apps);
  }
}

@riverpod
Future<Uint8List?> appIcon(Ref ref, String packageName) async {
  bool cancelled = false;
  ref.onDispose(() => cancelled = true);

  // 增加 100ms 延迟，过滤掉快速滑动的瞬间请求
  await Future.delayed(const Duration(milliseconds: 100));
  
  if (cancelled) return null;

  const platform = MethodChannel('com.cs.clash_sing_app_channel');
  try {
    final Uint8List? icon = await platform.invokeMethod('getAppIcon', {'package': packageName});
    return icon;
  } catch (e) {
    return null;
  }
}

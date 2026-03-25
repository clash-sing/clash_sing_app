import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/vm/app_package_model.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'split_tunneling_vm.g.dart';

enum SplitTunnelingMode {
  off,
  whitelist,
  blacklist;
}

class SplitTunnelingState {
  final List<AppPackageModel> allApps;
  final SplitTunnelingMode mode;
  final Set<String> selectedPackages;

  const SplitTunnelingState({
    required this.allApps,
    this.mode = SplitTunnelingMode.off,
    this.selectedPackages = const {},
  });

  SplitTunnelingState copyWith({
    List<AppPackageModel>? allApps,
    SplitTunnelingMode? mode,
    Set<String>? selectedPackages,
  }) =>
      SplitTunnelingState(
        allApps: allApps ?? this.allApps,
        mode: mode ?? this.mode,
        selectedPackages: selectedPackages ?? this.selectedPackages,
      );
}

@riverpod
class SplitTunnelingVm extends _$SplitTunnelingVm {
  static const platform = MethodChannel(appMethodChannel);
  static const methodLauncherApps = 'getLauncherApps';
  static const methodAllApps = 'getAllApps';

  @override
  Future<SplitTunnelingState> build() async {
    final List<dynamic> result = await platform.invokeMethod(methodLauncherApps);
    List<AppPackageModel> apps = result.map((e) {
      final map = Map<String, dynamic>.from(e);
      return AppPackageModel.fromJson(map);
    }).toList();
    // TODO: Load mode and selectedPackages from persistence
    return SplitTunnelingState(allApps: apps);
  }

  void updateMode(SplitTunnelingMode mode) {
    state = state.whenData((s) => s.copyWith(mode: mode));
  }

  void toggleApp(String packageName) {
    state = state.whenData((s) {
      final selected = Set<String>.from(s.selectedPackages);
      if (selected.contains(packageName)) {
        selected.remove(packageName);
      } else {
        selected.add(packageName);
      }
      return s.copyWith(selectedPackages: selected);
    });
  }
}

@riverpod
Future<Uint8List?> appIcon(Ref ref, String packageName) async {
  const methodAppIcon = 'getAppIcon';

  bool cancelled = false;
  ref.onDispose(() => cancelled = true);

  // 增加 100ms 延迟，过滤掉快速滑动的瞬间请求
  await Future.delayed(const Duration(milliseconds: 100));
  
  if (cancelled) return null;

  const platform = MethodChannel(appMethodChannel);
  try {
    final Uint8List? icon = await platform.invokeMethod(methodAppIcon, {'package': packageName});
    return icon;
  } catch (e) {
    return null;
  }
}

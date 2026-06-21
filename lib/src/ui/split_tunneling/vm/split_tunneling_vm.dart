import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/vm/app_package_model.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'split_tunneling_vm.g.dart';

enum SplitTunnelingMode {
  off(0),
  whitelist(1),
  blacklist(2);

  const SplitTunnelingMode(this.value);
  final int value;

  static SplitTunnelingMode fromValue(int value) {
    return SplitTunnelingMode.values.firstWhere((element) => element.value == value);
  }
}

class SplitTunnelingState {
  final List<AppPackageModel> appList;
  final SplitTunnelingMode mode;
  final Set<String> selectedPackages;

  const SplitTunnelingState({
    required this.appList,
    this.mode = SplitTunnelingMode.off,
    this.selectedPackages = const {},
  });

  SplitTunnelingState copyWith({
    List<AppPackageModel>? appList,
    SplitTunnelingMode? mode,
    Set<String>? selectedPackages,
  }) => SplitTunnelingState(
    appList: appList ?? this.appList,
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
    final intMode = CsSettingsStorage().getPerAppProxyMode();
    final SplitTunnelingMode mode = SplitTunnelingMode.fromValue(intMode);
    final appList = CsSettingsStorage().getAppList(mode.value);
    return SplitTunnelingState(appList: apps, mode: mode, selectedPackages: appList.toSet());
  }

  void updateMode(SplitTunnelingMode mode) {
    final appList = CsSettingsStorage().getAppList(mode.value);
    state = state.whenData((s) => s.copyWith(mode: mode, selectedPackages: appList.toSet()));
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

  void save() {
    state = state.whenData((s) {
      CsSettingsStorage().setAppList(s.selectedPackages.toList(growable: false), s.mode.value);
      return s;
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

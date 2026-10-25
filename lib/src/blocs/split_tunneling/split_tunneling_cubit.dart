import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/data/models/app_package_model.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'split_tunneling_state.dart';

/// 分应用代理中枢：应用列表加载、模式切换、选中集合与图标懒加载。
class SplitTunnelingCubit extends Cubit<SplitTunnelingState> {
  static const methodLauncherApps = 'getLauncherApps';
  static const methodAppIcon = 'getAppIcon';

  final MethodChannel _platform;

  /// 已发起图标请求的包名（去重，避免列表滚动时重复请求）
  final Set<String> _iconRequests = {};

  SplitTunnelingCubit({MethodChannel? platform})
    : _platform = platform ?? const MethodChannel(appMethodChannel),
      super(const SplitTunnelingState(appList: [])) {
    load();
  }

  Future<void> load() async {
    try {
      final List<dynamic> result = await _platform.invokeMethod(methodLauncherApps);
      final apps = result
          .map((e) => AppPackageModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final mode = SplitTunnelingMode.fromValue(
        CsSettingsStorage().getPerAppProxyMode(),
      );
      final appList = CsSettingsStorage().getAppList(mode.value);
      emit(
        SplitTunnelingState(
          appList: apps,
          mode: mode,
          selectedPackages: appList.toSet(),
          icons: state.icons,
          isLoading: false,
        ),
      );
    } catch (e) {
      emit(state.copyWith(isLoading: false, error: e.toString()));
    }
  }

  void updateMode(SplitTunnelingMode mode) {
    final appList = CsSettingsStorage().getAppList(mode.value);
    emit(state.copyWith(mode: mode, selectedPackages: appList.toSet()));
  }

  void toggleApp(String packageName) {
    final selected = Set<String>.from(state.selectedPackages);
    if (selected.contains(packageName)) {
      selected.remove(packageName);
    } else {
      selected.add(packageName);
    }
    emit(state.copyWith(selectedPackages: selected));
  }

  void save() {
    CsSettingsStorage().setAppList(
      state.selectedPackages.toList(growable: false),
      state.mode.value,
    );
  }

  /// 懒加载应用图标：100ms 延迟过滤快速滑动的瞬时请求，结果按包名缓存。
  Future<void> loadIcon(String packageName) async {
    if (_iconRequests.contains(packageName) ||
        state.icons.containsKey(packageName)) {
      return;
    }
    _iconRequests.add(packageName);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    Uint8List? icon;
    try {
      icon = await _platform.invokeMethod(methodAppIcon, {'package': packageName});
    } catch (_) {
      // 图标获取失败按无图标处理
    }
    if (isClosed) return;
    emit(state.copyWith(icons: {...state.icons, packageName: icon}));
  }
}

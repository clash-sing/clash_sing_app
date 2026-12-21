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

  /// 读到的应用，系统给的顺序
  List<AppPackageModel> _apps = const [];

  SplitTunnelingCubit({MethodChannel? platform})
    : _platform = platform ?? const MethodChannel(appMethodChannel),
      super(const SplitTunnelingState(appList: [])) {
    load();
  }

  Future<void> load() async {
    // 已保存的方式和名单先读出来：应用列表读不到时它们也要在状态里，
    // 否则这时点保存会把它们冲成「关闭」和空名单
    final mode = SplitTunnelingMode.fromValue(
      CsSettingsStorage().getPerAppProxyMode(),
    );
    final selected = CsSettingsStorage().getAppList(mode.value).toSet();
    try {
      final List<dynamic> result = await _platform.invokeMethod(methodLauncherApps);
      _apps = result
          .map((e) => AppPackageModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      emit(
        SplitTunnelingState(
          appList: _selectedFirst(selected),
          mode: mode,
          selectedPackages: selected,
          icons: state.icons,
          isLoading: false,
        ),
      );
    } catch (e) {
      emit(
        SplitTunnelingState(
          appList: const [],
          mode: mode,
          selectedPackages: selected,
          icons: state.icons,
          isLoading: false,
          error: e.toString(),
        ),
      );
    }
  }

  void updateMode(SplitTunnelingMode mode) {
    // 还没读完：读完会按已保存的方式覆盖回去，这时选的不算数。
    // 再点一次当前的方式：不重新读名单，没保存的勾选留着。
    if (state.isLoading || mode == state.mode) return;
    final selected = CsSettingsStorage().getAppList(mode.value).toSet();
    emit(state.copyWith(mode: mode, selectedPackages: selected, appList: _selectedFirst(selected)));
  }

  /// 已选的排在最前面，两部分各自保持系统给的顺序。
  /// 只在读完列表和换方式时排：勾选时就排，正在点的那一行会从手指下跳走。
  List<AppPackageModel> _selectedFirst(Set<String> selected) => [
    for (final app in _apps)
      if (selected.contains(app.packageName)) app,
    for (final app in _apps)
      if (!selected.contains(app.packageName)) app,
  ];

  void toggleApp(String packageName) {
    final selected = Set<String>.from(state.selectedPackages);
    if (selected.contains(packageName)) {
      selected.remove(packageName);
    } else {
      selected.add(packageName);
    }
    emit(state.copyWith(selectedPackages: selected));
  }

  /// 把 [packageNames] 都选上（用于「全选」当前列出的应用）；已选的保留。
  void selectAll(Iterable<String> packageNames) {
    emit(state.copyWith(selectedPackages: {...state.selectedPackages, ...packageNames}));
  }

  /// 全部取消选中。
  void clearSelection() {
    emit(state.copyWith(selectedPackages: <String>{}));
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

import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/data/models/app_package_model.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'split_tunneling_state.dart';

/// 分应用代理中枢：应用列表加载、模式切换、选中集合与图标懒加载。
class SplitTunnelingCubit extends Cubit<SplitTunnelingState> {
  static const methodLauncherApps = 'getLauncherApps';
  static const methodAppIcon = 'getAppIcon';

  final MethodChannel _platform;

  /// 包名 → 图标字节（没读到、没有图标是 null）。不放进状态里：每来一个图标只更新那一行，
  /// 不通知整页；有这一项就是已经请求过，列表来回滚动不重复请求
  final Map<String, ValueNotifier<Uint8List?>> _icons = {};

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
    var mode = SplitTunnelingMode.fromValue(
      CsSettingsStorage().getPerAppProxyMode(),
    );
    var selected = CsSettingsStorage().getAppList(mode.value).toSet();
    // 没读到、点「重试」：重新转圈；这中间改过的方式留着
    if (!state.isLoading) {
      mode = state.mode;
      selected = state.selectedPackages;
      emit(SplitTunnelingState(appList: const [], mode: mode, selectedPackages: selected));
    }
    try {
      final List<dynamic> result = await _platform.invokeMethod(methodLauncherApps);
      _apps = result
          .map((e) => AppPackageModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (isClosed) return;
      emit(
        SplitTunnelingState(
          appList: _selectedFirst(selected),
          mode: mode,
          selectedPackages: selected,
          isLoading: false,
        ),
      );
    } catch (e, stack) {
      AppLogger.w('读不到应用列表', error: e, stackTrace: stack);
      if (isClosed) return;
      emit(
        SplitTunnelingState(
          appList: const [],
          mode: mode,
          selectedPackages: selected,
          isLoading: false,
          failed: true,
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

  /// 全部取消选中。应用列表读取中不收：读完会按开始读时的名单写回来，清掉的又都选上。
  void clearSelection() {
    if (state.isLoading) return;
    emit(state.copyWith(selectedPackages: <String>{}));
  }

  void save() {
    CsSettingsStorage().setAppList(
      state.selectedPackages.toList(growable: false),
      state.mode.value,
    );
  }

  /// 这个应用的图标：第一次要的时候才去读，等 100ms 再读（快速滑过的那些行不排队）。
  ValueListenable<Uint8List?> iconOf(String packageName) => _icons.putIfAbsent(packageName, () {
    final icon = ValueNotifier<Uint8List?>(null);
    _loadIcon(packageName, icon);
    return icon;
  });

  Future<void> _loadIcon(String packageName, ValueNotifier<Uint8List?> into) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (isClosed) return;
    try {
      into.value = await _platform.invokeMethod(methodAppIcon, {'package': packageName});
    } catch (_) {
      // 图标获取失败按无图标处理
    }
  }
}

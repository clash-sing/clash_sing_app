import 'dart:io' as io;

import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'package:clash_sing_app/src/common/sing_box_providers.dart';

part 'windows_service_vm.g.dart';

/// Windows 端 `clash_sing_service` 系统服务的状态查询与生命周期管理。
///
/// - 非 Windows 平台 [build] 短路返回 [WindowsServiceStatus.unsupported]，不调用 helper。
/// - `keepAlive: true`：状态常驻，多处 watch 共享同一次结果
///   （与原 common 手写 `FutureProvider` 的常驻语义一致）。
/// - 主动重测用 [refresh]；安装服务用 [install]。
@Riverpod(keepAlive: true)
class WindowsServiceVM extends _$WindowsServiceVM {
  @override
  Future<WindowsServiceStatus> build() async {
    if (!io.Platform.isWindows) return WindowsServiceStatus.unsupported;
    return _query();
  }

  Future<WindowsServiceStatus> _query() {
    return ref.read(flutterSingBoxProvider).queryServiceStatus();
  }

  /// 主动刷新服务状态：重置为 loading 再重新查询。
  ///
  /// 非 Windows 平台直接置为 [WindowsServiceStatus.unsupported]，与 [build] 守卫一致。
  Future<void> refresh() async {
    if (!io.Platform.isWindows) {
      state = const AsyncData(WindowsServiceStatus.unsupported);
      return;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(_query);
  }

  /// 安装 Windows 系统服务；成功后刷新状态。
  ///
  /// 返回插件层 [FlutterSingBox.installService] 的结果（true 表示安装流程跑通）。
  Future<bool> install() async {
    final ok = await ref
        .read(flutterSingBoxProvider)
        .installService(_buildHelperConfig());
    if (ok) {
      await refresh();
    }
    return ok;
  }

  /// 构造安装服务所需的 [HelperConfig]，路径基于可执行文件同目录。
  HelperConfig _buildHelperConfig() {
    return HelperConfig(
      helperServiceName: windowsServiceName,
      helperServiceDisplayName: windowsServiceDisplayName,
      helperServiceDescription: windowsServiceDescription,
      singBoxExecute: p.join(_workingDir, 'sing-box.exe'),
      singBoxConfig: p.join(_workingDir, 'sing-box-config.json'),
      singBoxPort: 8890,
    );
  }
}

/// 可执行文件同目录（helper.exe / sing-box.exe 所在路径）；非 Windows 返回空串。
String get _workingDir =>
    io.Platform.isWindows ? p.dirname(io.Platform.resolvedExecutable) : '';

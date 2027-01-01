import 'dart:io' as io;

import 'package:clash_sing_app/src/injection.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'windows_service_state.dart';

/// Windows 系统服务中枢：状态查询、刷新与安装（替代原 WindowsServiceVM）。
///
/// 非 Windows 平台直接置为 [WindowsServiceStatus.unsupported]，不调用 helper。
class WindowsServiceCubit extends Cubit<WindowsServiceState> {
  final FlutterSingBox _singBox;

  WindowsServiceCubit({FlutterSingBox? singBox})
    : _singBox = singBox ?? sl<FlutterSingBox>(),
      super(const WindowsServiceState()) {
    refresh();
  }

  /// 安装要用的文件都在磁盘上。
  bool get canInstall => _singBox.kernelFilesError == null;

  Future<void> refresh() async {
    if (!io.Platform.isWindows) {
      emit(
        const WindowsServiceState(
          status: WindowsServiceStatus.unsupported,
          isLoading: false,
        ),
      );
      return;
    }
    emit(state.copyWith(isLoading: true));
    try {
      final status = await _singBox.queryServiceStatus();
      emit(WindowsServiceState(status: status, isLoading: false));
    } catch (e) {
      emit(
        WindowsServiceState(
          status: WindowsServiceStatus.unknown,
          isLoading: false,
          error: e.toString(),
        ),
      );
    }
  }

  /// 安装 Windows 系统服务；成功后刷新状态。
  Future<bool> install() async {
    final ok = await _singBox.installService(
      serviceName: windowsServiceName,
      displayName: windowsServiceDisplayName,
      description: windowsServiceDescription,
    );
    if (ok) {
      await refresh();
    }
    return ok;
  }
}

import 'dart:io' as io;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

import 'package:clash_sing_app/src/common/sing_box_providers.dart';

/// Windows 端 `clash_sing_service` 的安装/运行状态。
///
/// - 非 Windows 平台短路返回 [WindowsServiceStatus.unsupported]，不调用 helper。
/// - lazy：首次被 watch 时触发检测；状态常驻，多处 watch 共享同一次结果。
/// - 需重测时用 `ref.refresh(windowsServiceStatusProvider)`。
final windowsServiceStatusProvider =
    FutureProvider<WindowsServiceStatus>((ref) async {
  if (!io.Platform.isWindows) return WindowsServiceStatus.unsupported;
  return ref.watch(flutterSingBoxProvider).queryServiceStatus();
});

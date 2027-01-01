import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 连接前：启动 App 时有内核或服务程序的文件没有写成（Windows）的话，再写一次。
///
/// 返回还能不能连接。不能时，安装、更新系统服务也不要做：磁盘上可能是旧的文件，或者只写了一半。
/// 原因由 `VpnBloc` 启动前核对时给出。
Future<bool> ensureKernelFiles() async {
  try {
    final singBox = sl<FlutterSingBox>();
    await singBox.retryKernelFiles();
    return singBox.kernelFilesError == null;
  } catch (e) {
    AppLogger.w('核对内核文件失败: $e');
    return true;
  }
}

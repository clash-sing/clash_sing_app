import 'dart:io' show Directory, Platform;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 为纯 Dart 测试环境伪造 path_provider 方法通道：所有路径方法统一返回 [dir]。
///
/// CoreStorage 的存储根（getStorageDirectory / getProfilePath）由此解析；
/// 测试的 ProfileRepository 需注入指向同一 [dir] 的 pathOf（用
/// [testProfilePathOf]），仓库写出的配置文件才能被 CoreStorage 派生路径
/// 读到（两者路径规则一致：`<dir>/profiles/profile_<id>.json`）。
void mockPathProviderChannel(String dir) {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => dir,
      );
}

/// 与 CoreStorage.getProfilePath 同规则的测试路径派生。
String testProfilePath(String dir, int id) =>
    '$dir${Platform.pathSeparator}profiles${Platform.pathSeparator}profile_$id.json';

/// 构造供 ProfileRepository.pathOf 注入的闭包：路径同
/// [testProfilePath]，并保证父目录存在（仓库的原子写依赖父目录已建，
/// 生产路径由 CoreStorage.getProfilePath 负责创建，注入时须测试自建）。
Future<String> Function(int) testProfilePathOf(String dir) {
  return (id) async {
    final path = testProfilePath(dir, id);
    await Directory(
      '$dir${Platform.pathSeparator}profiles',
    ).create(recursive: true);
    return path;
  };
}

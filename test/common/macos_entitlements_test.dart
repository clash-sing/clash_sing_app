import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('macOS Runner 的 DebugProfile 与 Release entitlements 都声明了用户选择文件只读权限', () {
    // App Sandbox 开启时，file_picker_darwin 打开文件选择框前会检查
    // com.apple.security.files.user-selected.read-only（或 read-write），
    // 缺少时会直接抛出 PlatformException(ENTITLEMENT_NOT_FOUND)。
    // 添加本地订阅文件与规则选择文件都只需要读取，按最小权限声明 read-only。
    final pattern = RegExp(
      r'<key>com\.apple\.security\.files\.user-selected\.read-only</key>\s*<true/>',
    );
    for (final path in [
      'macos/Runner/DebugProfile.entitlements',
      'macos/Runner/Release.entitlements',
    ]) {
      final content = File(path).readAsStringSync();
      expect(
        pattern.hasMatch(content),
        isTrue,
        reason: '$path 缺少 com.apple.security.files.user-selected.read-only',
      );
    }
  });
}

import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // debugPrint 在正式包里也会写进系统日志（安卓的 logcat）。插件导入订阅、调内核接口时用它打印过程，
  // 里面可能有订阅地址、节点地址和密码
  late List<String?> written;
  late DebugPrintCallback old;

  setUp(() {
    old = debugPrint;
    written = [];
    debugPrint = (message, {wrapWidth}) => written.add(message);
  });
  tearDown(() => debugPrint = old);

  test('正式包：debugPrint 不写系统日志', () {
    AppLogger.muteDebugPrint(release: true);
    debugPrint('vless://password@example.com:443');
    expect(written, isEmpty);
  });

  test('调试包：debugPrint 照旧', () {
    AppLogger.muteDebugPrint(release: false);
    debugPrint('示例');
    expect(written, ['示例']);
  });
}

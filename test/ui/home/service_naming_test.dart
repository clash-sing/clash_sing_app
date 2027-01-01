import 'dart:ui';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Windows 上托管内核的那个服务，界面上只有一种叫法：「系统服务」（英文 system service），
/// 不写包名，不叫「服务组件」「Clash Sing 服务」。
void main() {
  const locales = [Locale('zh'), Locale('en'), Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')];

  // 都写出「系统服务」的那些
  List<String> texts(S s) => [
    s.serviceNotInstalledTitle,
    s.serviceInstallingTitle,
    s.serviceRestoreStarting,
    s.helperUpdateRestarting,
    s.helperUpdateDialogTitle,
    s.helperUpdateDialogMessage,
    s.serviceRestoreDialogTitle,
    s.serviceRestoreDialogMessage,
  ];

  for (final locale in locales) {
    test('$locale：服务相关的对话框都叫「系统服务」，不露包名', () {
      final s = lookupS(locale);
      final name = locale.languageCode == 'en' ? RegExp('system service', caseSensitive: false) : RegExp('系[统統]服[务務]');
      for (final text in texts(s)) {
        expect(text, contains(name), reason: text);
      }
      // 正文紧跟在标题下面，用「它」指标题里的系统服务，不另起名字
      for (final text in [...texts(s), s.serviceNotInstalledMessage]) {
        expect(text, isNot(contains('clash_sing_service')), reason: text);
        expect(text, isNot(contains(RegExp('服[务務]组件|服務元件|Clash Sing 服[务務]|Clash Sing service'))), reason: text);
      }
    });
  }

  test('没有检测到服务的说明：服务状态查不出来时也用它，所以只说没检测到，不说没装', () {
    final zh = lookupS(const Locale('zh'));
    expect(zh.serviceNotInstalledTitle, '没有检测到系统服务');
    expect(zh.serviceNotInstalledMessage, 'Clash Sing 连接时要用到它。安装时会请求管理员权限。');
    expect(zh.serviceNotInstalledMessage, isNot(contains(RegExp('没装|没有安装|未安装'))));
  });
}

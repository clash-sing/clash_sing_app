import 'dart:ui';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const kernelExited =
    'start failed: sing-box exited: exit status 1; recent output: FATAL[0000] start service: start inbound: '
    'configure tun interface: Access is denied.';

void main() {
  friendlyErrorTests();
  group('VpnErrorText.isRuleSetDownloadError', () {
    test('识别 Android libbox 的首次规则集下载失败', () {
      const raw =
          'start or reload service: start router: (initialize rule-set[1]: '
          'initial rule-set: geoip-cn: Get '
          '"https://testingcf.jsdelivr.net/gh/SagerNet/sing-geoip@rule-set/geoip-cn.srs": '
          '(dial wlan0 (16): dial tcp: connection refused)';

      expect(VpnErrorText.isRuleSetDownloadError(raw), isTrue);
    });

    test('识别 Windows helper 透出的 sing-box FATAL 文本', () {
      const raw =
          'start failed: sing-box exited: exit status 1; recent output: '
          'FATAL[0000] start service: start router: initialize rule-set[1]: '
          'initial rule-set: geosite-cn: Get '
          '"https://testingcf.jsdelivr.net/gh/SagerNet/sing-geosite@rule-set/geosite-cn.srs": '
          'dial tcp: i/o timeout';

      expect(VpnErrorText.isRuleSetDownloadError(raw), isTrue);
    });

    test('普通启动错误不误判', () {
      expect(
        VpnErrorText.isRuleSetDownloadError(
          'start service: start inbound: listen tcp 127.0.0.1:7890: bind: address already in use',
        ),
        isFalse,
      );
      expect(VpnErrorText.isRuleSetDownloadError(''), isFalse);
    });
  });

  group('VpnErrorText.kindOf：生效配置读不出来', () {
    test('Windows helper 透出的 sing-box「read config at」：归为配置文件不在', () {
      const raw =
          'start failed: sing-box exited: exit status 1; recent output: '
        r'FATAL[0000] read config at C:\Users\example\AppData\Local\com.clashsing\clash_sing_app\using_config.json: '
        r'open C:\Users\example\AppData\Local\com.clashsing\clash_sing_app\using_config.json: '
        'The system cannot find the file specified.';

      expect(VpnErrorText.kindOf(raw), VpnErrorKind.configMissing);
    });

    test('配置能读、内容有错（decode config）：不归为配置文件不在', () {
      expect(VpnErrorText.kindOf('start service: decode config: EOF'), VpnErrorKind.other);
    });
  });

  test('VpnErrorText.kindOf：Windows 上内核文件没有写成，单独一类', () {
    for (final raw in ['kernel files not written: sing-box.exe', 'Exception: kernel files not written: libcronet.dll']) {
      expect(VpnErrorText.kindOf(raw), VpnErrorKind.kernelFiles, reason: raw);
    }
  });

  group('VpnErrorText.kindOf：Windows 连不上系统服务', () {
    test('连不上服务、没有装过服务：归为连不上系统服务', () {
      for (final raw in [
        'DioException [connection error]: The connection errored: 由于目标计算机积极拒绝，无法连接。',
        'DioException [connection timeout]: The request connection took longer than 0:00:15.000000.',
        'Helper config not found',
        'Exception: Helper config not found',
      ]) {
        expect(VpnErrorText.kindOf(raw), VpnErrorKind.serviceNotRunning, reason: raw);
      }
    });

    test('服务有回应、是内核没起来：不归为连不上系统服务', () {
      expect(VpnErrorText.kindOf(kernelExited), VpnErrorKind.other);
    });
  });

  test('内核文件被安全软件拦下或删掉、没能拉起来：同样认得出', () {
    const raw = r'start failed: fork/exec C:\Users\example\sing-box.exe: Access is denied.';
    expect(VpnErrorText.hintOf(raw), VpnErrorHint.kernelNotStarted);
    expect(VpnErrorText.sentenceOf(lookupS(const Locale('zh')), raw), '启动内核时出错，全部原因在日志里。');
  });

  test('认不出是哪一类的内核启动错误：英文也只说启动时出错，不断言没有启动起来', () {
    expect(
      VpnErrorText.sentenceOf(lookupS(const Locale('en')), kernelExited),
      'An error occurred while starting the core. The full reason is in the logs.',
    );
  });

  test('服务透出的内核退出：认得出；端口、订阅配置的问题照旧说得更具体', () {
    expect(VpnErrorText.hintOf(kernelExited), VpnErrorHint.kernelNotStarted);
    expect(
      VpnErrorText.hintOf('$kernelExited listen tcp 127.0.0.1:7890: bind: address already in use'),
      VpnErrorHint.portInUse,
    );
    expect(VpnErrorText.hintOf('$kernelExited decode config: EOF'), VpnErrorHint.badConfig);
  });

  test('订阅的配置内核读不了：手机的提示条写一句中文，电脑上照旧写原文；人自己加的规则不算订阅的', () {
    final l10n = lookupS(const Locale('zh'));
    const decode = 'start service: decode config: outbounds[3].method: unknown method';
    const node = 'start service: initialize outbound[2]: unknown method: example';
    const rule = 'start service: decode config: route.rules[0].domain_regex: example';
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    for (final raw in [decode, node]) {
      expect(VpnErrorText.sentenceOf(l10n, raw), '连接失败：订阅的配置有问题，先更新订阅，还不行就联系服务商');
    }
    expect(VpnErrorText.sentenceOf(l10n, rule), isNull);
    expect(VpnErrorText.sentenceOf(l10n, 'start service: something else'), isNull, reason: '认不出的写原文');
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(VpnErrorText.sentenceOf(l10n, decode), isNull);
  });

  group('VpnErrorText.isVpnPermissionDenied', () {
    test('识别 Android 插件在用户拒绝 VPN 授权时抛出的 PlatformException 文本', () {
      const raw = 'PlatformException(VPN_PERMISSION_DENIED, 用户拒绝了VPN权限, null, null)';

      expect(VpnErrorText.isVpnPermissionDenied(raw), isTrue);
    });

    test('其它启动错误不误判', () {
      expect(VpnErrorText.isVpnPermissionDenied('start service: decode config: EOF'), isFalse);
    });
  });
}

/// 给普通用户看的连接失败提示：不显示原始的异常文本。
void friendlyErrorTests() {
  test('系统 VPN 授权被拒绝：归为「没有权限」', () {
    expect(
      VpnErrorText.kindOf('PlatformException(VPN_PERMISSION_DENIED, 用户拒绝了VPN权限, null, null)'),
      VpnErrorKind.permissionDenied,
    );
  });

  test('规则集下载失败：归为「规则集」', () {
    expect(
      VpnErrorText.kindOf('initial rule-set: geosite-cn: Get "https://x": context deadline exceeded'),
      VpnErrorKind.ruleSetDownload,
    );
  });

  test('其它错误：归为「其它」，原因里去掉 PlatformException 的外壳', () {
    const raw = 'PlatformException(VPN_ERROR, start service: listen tcp 127.0.0.1:7890: bind: address already in use, null, null)';
    expect(VpnErrorText.kindOf(raw), VpnErrorKind.other);
    expect(VpnErrorText.reasonOf(raw), 'start service: listen tcp 127.0.0.1:7890: bind: address already in use');
  });

  test('不是 PlatformException 的文本：原因就是它自己的第一行，过长时截断', () {
    expect(VpnErrorText.reasonOf('decode config: unknown field\nstack...'), 'decode config: unknown field');
    final long = 'x' * 400;
    expect(VpnErrorText.reasonOf(long).length, lessThanOrEqualTo(161));
    expect(VpnErrorText.reasonOf(long).endsWith('…'), isTrue);
  });

  // Go 在 Windows 上取系统错误文本时先要英文，系统里没有英文资源就用系统语言
  test('端口被占用：英文、简体中文、繁体中文 Windows 的系统说法都认得出', () {
    for (final raw in [
      'listen tcp 127.0.0.1:7890: bind: address already in use',
      'listen tcp 127.0.0.1:7890: bind: Only one usage of each socket address (protocol/network address/port) is normally permitted.',
      'listen tcp 127.0.0.1:7890: bind: 通常每个套接字地址(协议/网络地址/端口)只允许使用一次。',
      'listen tcp 127.0.0.1:7890: bind: 一次只能用一個通訊端位址 (通訊協定/網路位址/連接埠)。',
    ]) {
      expect(VpnErrorText.hintOf(raw), VpnErrorHint.portInUse, reason: raw);
    }
  });
}

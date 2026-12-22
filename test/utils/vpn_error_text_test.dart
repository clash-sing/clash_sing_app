import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_test/flutter_test.dart';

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

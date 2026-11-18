import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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

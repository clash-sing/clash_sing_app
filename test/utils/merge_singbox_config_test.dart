import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:flutter_test/flutter_test.dart';

// 生成的判别子类构造仅收 tag，其余字段构造后级联赋值
List<Inbound> _sampleInbounds() => [
      TunInbound(tag: 'tun'),
      MixedInbound(tag: 'mixed')
        ..listen = '127.0.0.1'
        ..listenPort = 8890,
    ];

void main() {
  group('applyModeToInbounds', () {
    test('systemProxy 模式移除 tun,端口注入', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.systemProxy, 7890, isDesktop: true,
      );
      expect(result.any((e) => e.type == InboundType.tun), isFalse);
      expect(result.whereType<MixedInbound>().single.listenPort, 7890);
    });

    test('tun 模式保留 tun 并设 interfaceName', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.tun, 8890, isDesktop: true,
      );
      expect(result.whereType<TunInbound>().single.interfaceName, 'Clash-Sing-Tun');
      expect(result.whereType<MixedInbound>().single.listenPort, 8890);
    });

    test('移动端(isDesktop=false)tun 模式不设 interfaceName', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.tun, 8890, isDesktop: false,
      );
      expect(result.any((e) => e.type == InboundType.tun), isTrue);
      expect(result.whereType<TunInbound>().single.interfaceName, isNull);
    });
  });
}

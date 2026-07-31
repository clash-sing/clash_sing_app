import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

List<Inbound> _sampleInbounds() => [
      Inbound(tag: 'tun', type: InboundType.tun),
      Inbound(tag: 'mixed', type: InboundType.mixed, listen: '127.0.0.1', listenPort: 8890),
    ];

void main() {
  group('applyModeToInbounds', () {
    test('systemProxy 模式移除 tun,端口注入', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.systemProxy, 7890, isDesktop: true,
      );
      expect(result.any((e) => e.type == InboundType.tun), isFalse);
      expect(result.singleWhere((e) => e.type == InboundType.mixed).listenPort, 7890);
    });

    test('tun 模式保留 tun 并设 interfaceName', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.tun, 8890, isDesktop: true,
      );
      final tun = result.singleWhere((e) => e.type == InboundType.tun);
      expect(tun.interfaceName, 'Clash-Sing-Tun');
      expect(result.singleWhere((e) => e.type == InboundType.mixed).listenPort, 8890);
    });

    test('移动端(isDesktop=false)tun 模式不设 interfaceName', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.tun, 8890, isDesktop: false,
      );
      expect(result.any((e) => e.type == InboundType.tun), isTrue);
      expect(result.singleWhere((e) => e.type == InboundType.tun).interfaceName, isNull);
    });
  });
}

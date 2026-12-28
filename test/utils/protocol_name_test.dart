import 'package:clash_sing_app/src/utils/protocol_name.dart';
import 'package:flutter_test/flutter_test.dart';

/// 节点行上协议的写法和各协议官方的写法一样（内核给的是全小写的类型名）。
void main() {
  test('协议名按官方的写法', () {
    expect(
      ['shadowsocks', 'vmess', 'vless', 'trojan', 'hysteria2', 'tuic', 'anytls', 'wireguard', 'http', 'socks'].map(protocolName),
      ['Shadowsocks', 'VMess', 'VLESS', 'Trojan', 'Hysteria2', 'TUIC', 'AnyTLS', 'WireGuard', 'HTTP', 'SOCKS'],
    );
  });

  test('不认识的照原样写', () => expect(protocolName('someproto'), 'someproto'));
}

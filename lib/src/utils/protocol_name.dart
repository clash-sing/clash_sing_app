/// 协议的官方写法。内核给的类型名全是小写。
const _names = {
  'anytls': 'AnyTLS',
  'block': 'Block',
  'direct': 'Direct',
  'dns': 'DNS',
  'http': 'HTTP',
  'hysteria': 'Hysteria',
  'hysteria2': 'Hysteria2',
  'naive': 'NaiveProxy',
  'shadowsocks': 'Shadowsocks',
  'shadowsocksr': 'ShadowsocksR',
  'shadowtls': 'ShadowTLS',
  'socks': 'SOCKS',
  'ssh': 'SSH',
  'tailscale': 'Tailscale',
  'tor': 'Tor',
  'trojan': 'Trojan',
  'tuic': 'TUIC',
  'vless': 'VLESS',
  'vmess': 'VMess',
  'wireguard': 'WireGuard',
};

/// 界面上写的协议名；不认识的照原样写。
String protocolName(String type) => _names[type] ?? type;

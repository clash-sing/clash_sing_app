import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 一块网卡：名字和它的 IPv4 地址。
typedef LanInterface = ({String name, List<InternetAddress> addresses});

/// 局域网 Web 导入服务：TV 端临时起 HTTP 服务，手机浏览器打开
/// http://`<TV的IP>:<端口>` 粘贴订阅 URL 推送到 TV。
///
/// 仅在导入流程期间存活：随机端口、一次性提交、超时自动关停。
class WebImportService {
  WebImportService._({Future<List<LanInterface>> Function()? listInterfaces})
      : _listInterfaces = listInterfaces ?? _systemInterfaces;
  static final WebImportService instance = WebImportService._();
  factory WebImportService.forTest({Future<List<LanInterface>> Function()? listInterfaces}) =>
      WebImportService._(listInterfaces: listInterfaces);

  /// 列出本机网卡；测试替换成固定列表
  final Future<List<LanInterface>> Function() _listInterfaces;

  static Future<List<LanInterface>> _systemInterfaces() async {
    final list =
        await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
    return [for (final nic in list) (name: nic.name, addresses: nic.addresses)];
  }

  HttpServer? _server;
  Timer? _timer;
  void Function(Uri link, String? name)? _onSubmit;

  /// 每次 start / stop 加一。start 里每个 await 之后比对：变了说明这次启动
  /// 已经被 stop 或新的 start 取代，关掉自己绑定的端口后返回 null，
  /// 不覆盖新一次的服务和回调。
  int _generation = 0;

  bool get isRunning => _server != null;

  /// 上一次 [start] 返回 null 是因为取不到局域网地址。每次 start 开始时复位；
  /// 绑定端口失败、被 stop 或新的 start 取代时保持为假，页面据此决定写不写这条原因。
  bool get noLanAddress => _noLanAddress;
  bool _noLanAddress = false;

  /// 启动并返回展示用 URL；bind 连续失败 3 次、取不到局域网 IP，
  /// 或启动过程中被 [stop] / 新的 [start] 取代时返回 null。
  Future<Uri?> start({
    required void Function(Uri subscribeLink, String? name) onSubmit,
    Duration timeout = const Duration(minutes: 5),
  }) async {
    _noLanAddress = false;
    // stop 同步把代次号加一：在第一个 await 之前读出代次号，紧跟着发来的 stop
    // 或新的 start 加的一才会落在这次启动的代次号之后，下面的比对才看得到
    final stopping = stop();
    final generation = _generation;
    await stopping;
    if (generation != _generation) return null;
    HttpServer? bound;
    for (var i = 0; i < 3 && bound == null; i++) {
      try {
        bound = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      } on SocketException {
        // 端口冲突等瞬时错误：换随机端口重试
      }
    }
    if (bound == null) return null;
    if (generation != _generation) {
      await bound.close(force: true);
      return null;
    }
    String? ip;
    try {
      ip = pickLanAddress(await _listInterfaces());
    } catch (_) {
      // 列网卡失败按取不到地址处理：抛出去的话绑好的端口没人关，页面也停在启动中
      ip = null;
    }
    if (ip == null || generation != _generation) {
      if (generation == _generation) _noLanAddress = true;
      await bound.close(force: true);
      return null;
    }
    final server = bound;
    _server = server;
    _onSubmit = onSubmit;
    _resetTimer(timeout);
    server.listen((request) => _handle(request, timeout),
        onError: (_) {}, onDone: () {
      if (identical(_server, server)) _server = null;
    });
    return Uri(scheme: 'http', host: ip, port: server.port);
  }

  /// 隧道、464XLAT 等虚拟网卡的名字前缀：它们的地址同一局域网里的手机连不上。
  /// 464XLAT 的网卡在 Android 10 以前叫 clat4，之后叫 v4-<网卡>（如 v4-wlan0）。
  static const _virtualPrefixes = ['tun', 'tap', 'ppp', 'wg', 'ipsec', 'clat', 'v4-', 'dummy', 'rmnet', 'p2p'];

  /// Wi-Fi、有线网卡的名字前缀（Android 上是 wlan / eth，其它系统常见 en）。
  static const _lanPrefixes = ['wlan', 'eth', 'en'];

  /// 从网卡列表里选手机能连上的局域网 IPv4。
  ///
  /// 跳过回环、链路本地（169.254/16）、464XLAT（192.0.0.0/29）地址和虚拟网卡：VPN 连着时隧道网卡
  /// （如 tun0）常排在 Wi-Fi 前面，取第一个地址会拿到隧道地址。
  /// 优先 Wi-Fi、有线网卡；名字认不出时取私有网段（10/8、172.16/12、192.168/16）的地址；
  /// 都没有时退回第一个剩下的地址（厂商自定义的网卡名、运营商级 NAT 100.64/10 等非私有网段的局域网）。
  static String? pickLanAddress(List<LanInterface> interfaces) {
    String? privateFallback;
    String? anyFallback;
    for (final nic in interfaces) {
      final name = nic.name.toLowerCase();
      if (_virtualPrefixes.any(name.startsWith)) continue;
      for (final addr in nic.addresses) {
        if (addr.type != InternetAddressType.IPv4 ||
            addr.isLoopback ||
            addr.isLinkLocal ||
            _isXlatIPv4(addr)) {
          continue;
        }
        if (_lanPrefixes.any(name.startsWith)) return addr.address;
        if (privateFallback == null && _isPrivateIPv4(addr)) privateFallback = addr.address;
        anyFallback ??= addr.address;
      }
    }
    return privateFallback ?? anyFallback;
  }

  /// 192.0.0.0/29：464XLAT 本机一侧的地址（RFC 7335），网卡名认不出时也不能给手机。
  static bool _isXlatIPv4(InternetAddress addr) {
    final b = addr.rawAddress;
    return b[0] == 192 && b[1] == 0 && b[2] == 0 && b[3] < 8;
  }

  static bool _isPrivateIPv4(InternetAddress addr) {
    final b = addr.rawAddress;
    return b[0] == 10 || (b[0] == 172 && b[1] >= 16 && b[1] <= 31) || (b[0] == 192 && b[1] == 168);
  }

  /// 当前的代次号。[start] 在同步部分就定下这次启动的代次号，
  /// 调用 start 之后立刻读到的就是它，留给 [stopIfCurrent] 用。
  int get generation => _generation;

  /// 只在服务仍是代次号为 [generation] 的那一次启动时关停。
  ///
  /// 服务是全局单例：旧页面在退出动画结束后才清理，这时新打开的导入页可能已经
  /// 重新启动了服务，无条件 [stop] 会把新页面的服务关掉。
  Future<void> stopIfCurrent(int generation) async {
    if (generation != _generation) return;
    await stop();
  }

  Future<void> stop() async {
    _generation++;
    _timer?.cancel();
    _timer = null;
    final server = _server;
    _server = null;
    _onSubmit = null;
    await server?.close(force: true);
  }

  void _resetTimer(Duration timeout) {
    _timer?.cancel();
    _timer = Timer(timeout, () => stop());
  }

  Future<void> _handle(HttpRequest request, Duration timeout) async {
    _resetTimer(timeout);
    try {
      if (request.method == 'GET' && request.uri.path == '/') {
        await _respond(request, 200, _formHtml);
      } else if (request.method == 'POST' && request.uri.path == '/import') {
        final body = await utf8.decoder.bind(request).join();
        final fields = Uri.splitQueryString(body);
        final rawUrl = fields['url']?.trim() ?? '';
        final name = fields['name']?.trim();
        final link = Uri.tryParse(rawUrl);
        final valid = link != null &&
            (link.isScheme('http') || link.isScheme('https')) &&
            link.host.isNotEmpty;
        if (!valid) {
          await _respond(request, 400, _resultHtml(false));
          return;
        }
        // 先同步发起 200 成功页响应（write + close 已发起），在等待响应刷盘完成
        // 之前同步触发 onSubmit：若等 close() 的 Future 完成后再触发，客户端可能
        // 已读完响应体并断言回调未触发（同 isolate 下事件时序竞态，实测必现）。
        final respondDone = _respond(request, 200, _resultHtml(true));
        _onSubmit?.call(link, (name == null || name.isEmpty) ? null : name);
        await respondDone;
        // 首个有效提交后由 UI 关停（此处不自动 stop，便于 UI 展示结果态）
      } else {
        await _respond(request, 404, 'Not Found');
      }
    } catch (_) {
      try {
        await _respond(request, 500, 'Error');
      } catch (_) {}
    }
  }

  Future<void> _respond(HttpRequest request, int status, String html) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.html;
    request.response.write(html);
    await request.response.close();
  }

  static const _formHtml = '''
<!DOCTYPE html><html lang="zh"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>ClashSing 订阅导入</title>
<style>body{font-family:sans-serif;max-width:480px;margin:40px auto;padding:0 16px}
input,button{width:100%;box-sizing:border-box;padding:12px;margin-top:12px;font-size:16px}
button{background:#1E6B52;color:#fff;border:0;border-radius:8px}</style></head>
<body><h3>ClashSing 订阅导入</h3>
<form method="POST" action="/import">
<label>订阅链接（必填）</label>
<input name="url" placeholder="https://..." required>
<label>名称（可选）</label>
<input name="name" placeholder="我的订阅">
<button type="submit">发送到 TV</button></form></body></html>''';

  static String _resultHtml(bool ok) => '''
<!DOCTYPE html><html lang="zh"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body><h3>${ok ? '已发送到电视，导入结果请在电视上查看' : '链接无效：只支持 http:// 或 https:// 开头的订阅链接'}</h3></body></html>''';
}

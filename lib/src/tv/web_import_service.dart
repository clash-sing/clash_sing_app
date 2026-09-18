import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 局域网 Web 导入服务：TV 端临时起 HTTP 服务，手机浏览器打开
/// http://`<TV的IP>:<端口>` 粘贴订阅 URL 推送到 TV。
///
/// 仅在导入流程期间存活：随机端口、一次性提交、超时自动关停。
class WebImportService {
  WebImportService._();
  static final WebImportService instance = WebImportService._();
  factory WebImportService.forTest() => WebImportService._();

  HttpServer? _server;
  Timer? _timer;
  void Function(Uri link, String? name)? _onSubmit;

  bool get isRunning => _server != null;

  /// 启动并返回展示用 URL；bind 连续失败 3 次或取不到局域网 IP 返回 null。
  Future<Uri?> start({
    required void Function(Uri subscribeLink, String? name) onSubmit,
    Duration timeout = const Duration(minutes: 5),
  }) async {
    await stop();
    _onSubmit = onSubmit;
    HttpServer? bound;
    for (var i = 0; i < 3 && bound == null; i++) {
      try {
        bound = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      } on SocketException {
        // 端口冲突等瞬时错误：换随机端口重试
      }
    }
    if (bound == null) return null;
    final ip = await _lanIp();
    if (ip == null) {
      await bound.close(force: true);
      return null;
    }
    _server = bound;
    _resetTimer(timeout);
    bound.listen((request) => _handle(request, timeout),
        onError: (_) {}, onDone: () => _server = null);
    return Uri(scheme: 'http', host: ip, port: bound.port);
  }

  /// 取本机局域网 IPv4（排除 loopback）
  Future<String?> _lanIp() async {
    final list =
        await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
    for (final nic in list) {
      for (final addr in nic.addresses) {
        if (!addr.isLoopback) return addr.address;
      }
    }
    return null;
  }

  Future<void> stop() async {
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
            (link.isScheme('http') || link.isScheme('https') || link.isScheme('file'));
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
<body><h3>${ok ? '已发送，请在 TV 上确认' : '链接无效：仅支持 http(s):// 或 file://'}</h3></body></html>''';
}

import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/tv/web_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late WebImportService service;
  setUp(() async {
    service = WebImportService.forTest();
  });
  tearDown(() async {
    await service.stop();
  });

  test('start 返回可访问的导入 URL，GET 返回表单页', () async {
    final url = await service.start(onSubmit: (_, _) {});
    expect(url, isNotNull);
    final client = HttpClient();
    addTearDown(client.close);
    final resp = await client.getUrl(url!).then((r) => r.close());
    expect(resp.statusCode, 200);
    final body = await resp.transform(utf8.decoder).join();
    expect(body, contains('<form'));
  });

  test('POST 有效 url 触发 onSubmit 且回 200', () async {
    Uri? gotLink; String? gotName;
    final url = await service.start(onSubmit: (link, name) { gotLink = link; gotName = name; });
    final client = HttpClient();
    addTearDown(client.close);
    final req = await client.postUrl(url!.resolve('/import'));
    req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
    const form = 'url=https%3A%2F%2Fexample.com%2Fsub&name=%E6%B5%8B%E8%AF%95';
    req.write(form);
    final resp = await req.close();
    expect(resp.statusCode, 200);
    await resp.transform(utf8.decoder).join();
    // onSubmit 在响应完成后同步触发
    expect(gotLink.toString(), 'https://example.com/sub');
    expect(gotName, '测试');
  });

  test('POST 空 url 回 400 且不触发 onSubmit', () async {
    var called = false;
    final url = await service.start(onSubmit: (_, _) => called = true);
    final client = HttpClient();
    addTearDown(client.close);
    final req = await client.postUrl(url!.resolve('/import'));
    req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
    req.write('url=');
    final resp = await req.close();
    expect(resp.statusCode, 400);
    expect(called, isFalse);
  });

  test('stop 后 isRunning 为 false 且端口不可再访问', () async {
    final url = await service.start(onSubmit: (_, _) {});
    await service.stop();
    expect(service.isRunning, isFalse);
    final client = HttpClient();
    addTearDown(client.close);
    expect(
      () => client.getUrl(url!).then((r) => r.close()),
      throwsA(anything),
    );
  });
}

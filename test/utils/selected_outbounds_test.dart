import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/selected_outbounds.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 安卓的通知栏可以换节点，那时界面进程可能不在，记着的选择是旧的。
void main() {
  late HttpServer kernel;
  late Map<String, String> now;

  setUp(() async {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    kernel = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    kernel.listen((request) {
      final group = request.uri.pathSegments.last;
      if (now[group] == null) request.response.statusCode = HttpStatus.notFound;
      request.response.write(jsonEncode({'name': group, 'now': ?now[group]}));
      request.response.close();
    });
    CsSettingsStorage().effectiveClashApiPort = kernel.port;
    SettingsStorage().rememberSelectedOutbounds(1, {'代理 组/一': 'node-a', 'gone': 'node-a'});
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await kernel.close(force: true);
  });

  test('内核在运行：用内核现在选着的，并记下来', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    now = {'代理 组/一': 'node-b'};
    const expected = {'代理 组/一': 'node-b', 'gone': 'node-a'};
    expect(await selectedOutboundsFor(1), expected);
    expect(SettingsStorage().selectedOutboundsFor(1), expected);
  });

  test('内核没有运行：用记着的', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await kernel.close(force: true);
    expect(await selectedOutboundsFor(1), {'代理 组/一': 'node-a', 'gone': 'node-a'});
  });

  test('别的平台没有通知栏的按钮：不问内核', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    now = {'代理 组/一': 'node-b'};
    expect(await selectedOutboundsFor(1), {'代理 组/一': 'node-a', 'gone': 'node-a'});
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/selected_outbounds.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_flutter_sing_box.dart';

/// 记着的选择可能是旧的：安卓的通知栏能换节点，那时界面进程可能不在；电脑上刚换完马上更新。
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

  test('不是当前订阅：不拿内核现在选着的，它原来选着的还记着', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    now = {'代理 组/一': 'node-b'};
    SettingsStorage().rememberSelectedOutbounds(2, {'代理 组/一': 'node-b'});
    expect(await selectedOutboundsFor(1), isEmpty);
    expect(SettingsStorage().everSelectedOutboundsFor(1), {'代理 组/一': 'node-a', 'gone': 'node-a'});
  });

  group('电脑上', () {
    late FakeFlutterSingBox box;
    setUp(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      now = {'代理 组/一': 'node-b'};
      box = FakeFlutterSingBox();
      sl.registerSingleton<VpnBloc>(VpnBloc(singBox: box)..add(const VpnInitRequested()));
      await pumpEventQueue();
    });
    tearDown(() async {
      await sl<VpnBloc>().close();
      await sl.reset();
      await box.dispose();
    });

    test('连着：用内核的。界面每秒才读一次，刚换了节点马上更新时，记着的还是旧的', () async {
      box.proxyStateController.add(const ProxyStarted());
      await pumpEventQueue();
      expect(await selectedOutboundsFor(1), {'代理 组/一': 'node-b', 'gone': 'node-a'});
    });

    test('没连接：不去连内核的端口，用记着的', () async {
      expect(await selectedOutboundsFor(1), {'代理 组/一': 'node-a', 'gone': 'node-a'});
    });
  });
}

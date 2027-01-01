import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart' show CsSettingsStorage, ProxyStarted;

/// 订阅 [profileId] 的各个手动选择的代理组现在选着的节点（代理组 → 节点）；不是当前订阅时为空。
///
/// 内核在运行时问内核，否则用界面记下的那一份。记下的可能是旧的：安卓的通知栏也能换节点，那时界面
/// 进程可能不在；电脑上界面每秒才读一次，用户刚换了节点就更新时还没读到。
Future<Map<String, String>> selectedOutboundsFor(int profileId) async {
  final settings = SettingsStorage();
  final selected = settings.selectedOutboundsFor(profileId);
  if (selected.isEmpty) return selected;
  // 电脑上没连接时不问：Windows 连一个没有程序在听的本机端口，要等到超时才报错
  if (defaultTargetPlatform != TargetPlatform.android &&
      !(sl.isRegistered<VpnBloc>() && sl<VpnBloc>().state.proxyState is ProxyStarted)) {
    return selected;
  }
  final current = {...selected};
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 1)
    // 环境变量里的代理（http_proxy）不用在本机接口上
    ..findProxy = (_) => 'DIRECT';
  final port = CsSettingsStorage().effectiveClashApiPort ?? CsSettingsStorage().getClashApiPort();
  try {
    for (final group in selected.keys) {
      final uri = Uri(scheme: 'http', host: '127.0.0.1', port: port, pathSegments: ['proxies', group]);
      final body = await () async {
        final response = await (await client.getUrl(uri)).close();
        return response.transform(utf8.decoder).join();
      }().timeout(const Duration(seconds: 2));
      if ((jsonDecode(body) as Map<String, dynamic>)['now'] case final String now when now.isNotEmpty) {
        current[group] = now;
      }
    }
    settings.rememberSelectedOutbounds(profileId, current);
  } catch (_) {
    // 内核没有运行
  } finally {
    client.close(force: true);
  }
  return current;
}

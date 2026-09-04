import 'dart:convert';
import 'dart:io' as io;

import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/storage/append_rule_storage.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class MergeSingboxConfig {
  static Future<void> merge() async {
    final Profile? profile = ProfileStorage().getSelectedProfile();
    if (profile != null) {
      final srcFile = io.File(profile.typed.path);
      if (await srcFile.exists()) {
        final content = await srcFile.readAsString();
        final singBox = SingBox.fromJson(jsonDecode(content));
        await _mergeRules(singBox);
        await _mergeLog(singBox);
        await _mergeGlobalSettings(singBox);
        await _mergeExperimental(singBox);
        await _mergeInbounds(singBox);

        // 写入到配置文件
        await _writeUsingConfig(singBox);
      }
    }
  }

  static Future<void> _mergeLog(SingBox singBox) async {
    final logLevel = SettingsStorage().logLevel;
    if (logLevel != null) {
      Log log = switch (logLevel) {
        LogLevel.off => Log(disabled: true, level: LogLevel.error.level, timestamp: true),
        _ => Log(disabled: false, level: logLevel.level, timestamp: true),
      };
      singBox.log = log;
    }
  }

  static Future<void> _mergeRules(SingBox singBox) async {
    final appendRules = AppendRuleStorage().allRules();
    debugPrint('appendRules: $appendRules');
    for (final appendRule in appendRules) {
      Map<String, dynamic>? ruleMap;
      if (appendRule.target == AppendRuleTarget.direct) {
        ruleMap = {
          'outbound': OutboundType.direct,
          appendRule.name: [appendRule.value],
        };
      } else if (appendRule.target == AppendRuleTarget.reject) {
        ruleMap = {
          'action': RuleAction.reject,
          appendRule.name: [appendRule.value],
        };
      } else if (appendRule.target == AppendRuleTarget.match) {
        ruleMap = {
          'action': RuleAction.route,
          appendRule.name: [appendRule.value],
          'outbound':
              singBox.route.routeFinal ??
              singBox.outbounds.where((element) => element.outbounds?.isNotEmpty == true).first.tag,
        };
      }
      if (ruleMap != null) {
        final routeRule = RouteRule.fromJson(ruleMap);
        singBox.route.rules.insert(0, routeRule);
      }
    }
  }

  static Future<void> _mergeGlobalSettings(SingBox singBox) async {
    final List<Outbound> outbounds = singBox.outbounds
        .where((outbound) => outbound.type == OutboundType.urltest)
        .toList();
    for (var outbound in outbounds) {
      outbound.url = SettingsStorage().testUrl ?? FlutterSingBoxConstants.defaultTestUrl;
    }
  }

  static Future<void> _writeUsingConfig(SingBox singBox) async {
    final io.File file = await ProfileStorage().getUsingConfig();
    if (!await file.exists()) {
      await file.create(recursive: true);
    }
    await file.writeAsString(jsonEncode(singBox.toJson()));
    ProfileStorage().setUsingConfig(file.parent.path);
  }

  static Future<void> _mergeExperimental(SingBox singBox) async {
    ClashApi clashApi = ClashApi(
      externalController: '127.0.0.1:${CsSettingsStorage().getClashApiPort()}',
      externalUi: 'ui',
      externalUiDownloadUrl: 'https://github.com/MetaCubeX/Yacd-meta/archive/gh-pages.zip',
    );
    if (singBox.experimental != null) {
      singBox.experimental!.clashApi = clashApi;
    } else {
      final experimental = Experimental(clashApi: clashApi);
      singBox.experimental = experimental;
    }
  }

  /// 根据代理模式调整 inbounds。`@visibleForTesting` 便于单测。
  @visibleForTesting
  static List<Inbound> applyModeToInbounds(
    List<Inbound> inbounds,
    ProxyMode mode,
    int port, {
    required bool isDesktop,
  }) {
    final result = [...inbounds];
    // mixed 端口统一从设置注入
    for (final ib in result) {
      if (ib.type == InboundType.mixed) {
        ib.listenPort = port;
      }
    }
    if (mode == ProxyMode.systemProxy && isDesktop) {
      // 系统代理模式: 移除 tun,避免 auto_route 接管全部流量使系统代理失效
      result.removeWhere((ib) => ib.type == InboundType.tun);
    } else {
      final tun = result.firstWhereOrNull((ib) => ib.type == InboundType.tun);
      if (tun != null && isDesktop) {
        tun.interfaceName = 'Clash-Sing-Tun';
      }
    }
    return result;
  }

  static Future<void> _mergeInbounds(SingBox singBox) async {
    singBox.inbounds = applyModeToInbounds(
      singBox.inbounds,
      CsSettingsStorage().proxyMode,
      CsSettingsStorage().mixedPort,
      isDesktop: io.Platform.isWindows || io.Platform.isLinux,
    );
  }
}

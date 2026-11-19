import 'dart:convert';
import 'dart:io' as io;

import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/tun_stack.dart';
import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';

class MergeSingboxConfig {
  static Future<void> merge() async {
    final repository = sl<ProfileRepository>();
    final ProfileEntry? entry =
        repository.getProfile(repository.selectedProfileId ?? 0);
    if (entry != null) {
      final srcFile = io.File(await CoreStorage().getProfilePath(entry.id));
      if (await srcFile.exists()) {
        final content = await srcFile.readAsString();
        final singBox = SingBox.fromJson(jsonDecode(content));
        await _mergeRules(singBox, entry.id);
        await _mergeLog(singBox);
        await _mergeGlobalSettings(singBox, entry);
        await _mergeExperimental(singBox);
        await _mergeInbounds(singBox);
        await _mergeRuleSetFallback(singBox);

        // 写入到配置文件
        await _writeUsingConfig(singBox, entry);
      }
    }
  }

  /// 给配置中的官方远端规则集补本地 `initial_path`（clash_sing_app#27）。
  ///
  /// 新导入的订阅已在插件 `provide()` 阶段写过；这里兜底覆盖两类存量配置：
  /// 升级前生成、没有该字段的档案，以及绕过模板的原生 sing-box JSON 订阅。
  /// 注入失败只记日志，不影响配置写出。
  static Future<void> _mergeRuleSetFallback(SingBox singBox) async {
    try {
      await RuleSetAssets.applyInitialPaths(singBox);
    } catch (error) {
      AppLogger.w(
        '注入规则集本地兜底路径失败(忽略)',
        tag: 'MergeSingboxConfig',
        error: error,
      );
    }
  }

  static Future<void> _mergeLog(SingBox singBox) async {
    final logLevel = SettingsStorage().logLevel;
    if (logLevel != null) {
      // 生成模型无参构造，字段构造后级联赋值
      final LogOptions log = switch (logLevel) {
        LogLevel.off =>
          LogOptions()
            ..disabled = true
            ..level = LogLevel.error.level
            ..timestamp = true,
        _ => LogOptions()
          ..disabled = false
          ..level = logLevel.level
          ..timestamp = true,
      };
      singBox.log = log;
    }
  }

  /// 合并两层附加规则(订阅层 + 全局层)到 route.rules 中嗅探动作之后。
  ///
  /// [AppendRuleRepository.effectiveRules] 已保证顺序:订阅层在前、全局层
  /// 在后,层内各自 position 升序;最终顺序为
  /// `[原有规则中 sniff 之前的部分, sniff, 订阅规则…, 全局规则…, 其余原有规则…]`
  /// ——订阅规则优先匹配原始规则,具体覆盖一般。
  ///
  /// 必须插在 `sniff` 之后:TUN 流量在嗅探前只有目标 IP,此时
  /// domain/domain_suffix 等域名条件匹配不到,规则会静默失效。配置没有
  /// sniff 动作时退回插到最前。
  static Future<void> _mergeRules(SingBox singBox, int profileId) async {
    final appendRules = sl<AppendRuleRepository>().effectiveRules(profileId);
    final List<Rule> mergedRules = [];
    for (final entry in appendRules) {
      final Object value = _typedRuleValue(entry);
      Map<String, dynamic>? ruleMap;
      if (entry.target == 'direct') {
        ruleMap = {
          'outbound': OutboundType.direct,
          entry.ruleType: [value],
        };
      } else if (entry.target == 'reject') {
        ruleMap = {
          'action': RuleAction.reject,
          entry.ruleType: [value],
        };
      } else if (entry.target == 'match') {
        ruleMap = {
          'action': RuleAction.route,
          entry.ruleType: [value],
          'outbound': singBox.route.final_ ?? _firstGroupTag(singBox),
        };
      }
      if (ruleMap != null) {
        mergedRules.add(Rule.fromJson(ruleMap));
      }
    }
    // 生成的 rules 为可空列表，缺省时先落一个空列表再插入
    final List<Rule> rules = singBox.route.rules ??= [];
    final int sniffIndex = rules.indexWhere(
      (rule) => rule.action == RuleAction.sniff,
    );
    rules.insertAll(sniffIndex >= 0 ? sniffIndex + 1 : 0, mergedRules);
  }

  /// 按 [RuleRegistry] 的输入类型把规则值还原成 sing-box 要求的 JSON 类型。
  ///
  /// `append_rules.value` 是 TEXT 列:界面添加(int)与 LegacyMigrator 迁移
  /// (旧 JSON 数字 → toString)都落成字符串,而 sing-box 的 `port` /
  /// `source_port` 只接受数字,原样写数组会让整份配置被拒收(issue #24)。
  /// 非数字型规则原样返回;数字无法解析时也保留原字符串,让内核报错而不是
  /// 在合并阶段抛异常。
  static Object _typedRuleValue(AppendRuleEntry entry) {
    if (RuleRegistry.rules[entry.ruleType]?.type == RuleInputType.number) {
      return int.tryParse(entry.value) ?? entry.value;
    }
    return entry.value;
  }

  /// 第一个带成员的组出站（selector/urltest）tag；`route.final` 缺省时的兜底。
  /// `outbounds` 字段只存在于两个判别子类上，经 switch 收窄取值。
  static String _firstGroupTag(SingBox singBox) {
    for (final outbound in singBox.outbounds) {
      final bool hasMembers = switch (outbound) {
        SelectorOutbound(:final outbounds) => outbounds?.isNotEmpty == true,
        UrltestOutbound(:final outbounds) => outbounds?.isNotEmpty == true,
        _ => false,
      };
      if (hasMembers) {
        return outbound.tag;
      }
    }
    // 与旧实现 .first 的空集合行为一致：无分组即抛错
    throw StateError('配置中不存在任何带成员的代理分组（selector/urltest）');
  }

  static Future<void> _mergeGlobalSettings(SingBox singBox, ProfileEntry entry) async {
    // url 字段只在 UrltestOutbound 判别子类上，whereType 收窄后直接赋值（生成类可变）
    // 测速 URL 按订阅回退链解析:profile 定制 → 全局设置 → 插件默认
    final urltests = singBox.outbounds.whereType<UrltestOutbound>().toList();
    for (final outbound in urltests) {
      outbound.url = resolveTestUrl(entry);
    }
  }

  static Future<void> _writeUsingConfig(SingBox singBox, ProfileEntry entry) async {
    final io.File file = await CoreStorage().getUsingConfig();
    if (!await file.exists()) {
      await file.create(recursive: true);
    }
    // Android 17 及以上隧道改用 gvisor 协议栈：默认协议栈的 TCP 转发会被系统的本地网络保护
    // 拦住（见 tun_stack.dart）
    final Map<String, dynamic> config = singBox.toJson();
    applyTunStack(config, await resolveTunStack());
    await file.writeAsString(jsonEncode(config));
    // 两键均为 best-effort 交接写:失败只记日志,不阻断 merge(原生侧按它们定位配置)
    try {
      CoreStorage().setUsingConfig(file.parent.path);
    } catch (error) {
      AppLogger.w('写入 using_config 交接键失败(忽略)', tag: 'MergeSingboxConfig', error: error);
    }
    try {
      CoreStorage().setSelectedProfileName(entry.name);
    } catch (error) {
      AppLogger.w('写入 selected_profile_name 交接键失败(忽略)', tag: 'MergeSingboxConfig', error: error);
    }
  }

  static Future<void> _mergeExperimental(SingBox singBox) async {
    // 生成模型无参构造，字段构造后级联赋值。
    // 不配置 external_ui（issue #21）：sing-box 的 clash api 监听前会同步下载网页面板
    // （仅 ui 目录为空时，走默认出站），弱网首连时把 Clash API 推迟 10 秒以上；
    // App 内无任何面板使用入口，去掉后首次连接少一次 GitHub 下载
    final ClashAPIOptions clashApi = ClashAPIOptions()
      ..externalController = '127.0.0.1:${CsSettingsStorage().getClashApiPort()}';
    if (singBox.experimental != null) {
      singBox.experimental!.clashApi = clashApi;
    } else {
      singBox.experimental = ExperimentalOptions()..clashApi = clashApi;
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
    // mixed 端口统一从设置注入（listenPort 只在 MixedInbound 判别子类上）
    for (final ib in result.whereType<MixedInbound>()) {
      ib.listenPort = port;
    }
    if (mode == ProxyMode.systemProxy && isDesktop) {
      // 系统代理模式: 移除 tun,避免 auto_route 接管全部流量使系统代理失效
      result.removeWhere((ib) => ib.type == InboundType.tun);
    } else {
      // interfaceName 只在 TunInbound 判别子类上
      final tun = result.whereType<TunInbound>().firstOrNull;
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

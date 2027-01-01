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
import 'package:clash_sing_app/src/utils/process_rule.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/tun_stack.dart';
import 'package:collection/collection.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

class MergeSingboxConfig {
  /// 测试用：覆盖 [_kernelRunsAsService] 的平台判断；为 null 时按平台判断。
  @visibleForTesting
  static bool? debugKernelRunsAsService;

  /// 测试用：覆盖 [_supportsProcessRules] 的平台判断；为 null 时按平台判断。
  @visibleForTesting
  static bool? debugSupportsProcessRules;

  /// 内核是否由系统服务（clash_sing_service）以 LocalSystem / root 身份启动。
  /// Windows、Linux 是；Android 上内核在 App 自己的权限下运行。
  static bool get _kernelRunsAsService =>
      debugKernelRunsAsService ?? (io.Platform.isWindows || io.Platform.isLinux);

  /// 当前平台内核是否支持按进程匹配（macOS NetworkExtension 沙盒不支持 findConnectionOwner）。
  static bool get _supportsProcessRules =>
      debugSupportsProcessRules ?? (debugKernelRunsAsService ?? !io.Platform.isMacOS);

  static Future<void> merge() async {
    final repository = sl<ProfileRepository>();
    // 每次打开 App 都先合并一次：全新安装时还没有订阅，记下的是空的
    SettingsStorage().sharedCacheProfiles ??= {for (final profile in repository.getProfiles()) profile.id};
    final ProfileEntry? entry =
        repository.getProfile(repository.selectedProfileId ?? 0);
    if (entry != null) {
      final srcFile = io.File(await CoreStorage().getProfilePath(entry.id));
      if (await srcFile.exists()) {
        final selection = _selectionOf(entry.id);
        final content = await srcFile.readAsString();
        final bool restrict = _kernelRunsAsService;
        final singBox = _readSubscription(jsonDecode(content) as Map<String, dynamic>, restrict: restrict);
        // 系统代理模式不用 tun，它和 [_kernelRunsAsService] 是同样的平台才有
        final bool usesTun = !restrict || CsSettingsStorage().proxyMode == ProxyMode.tun;
        _splitCache(singBox, entry.id, restrict: restrict);
        Set<String> unusable = const {};
        if (restrict) {
          // 只有 tun 的取值要用模板
          final bool hasTun = singBox.inbounds.any((i) => i is TunInbound);
          unusable = _restrictSubscription(singBox, hasTun ? await _templateTun() : null, usesTun: usesTun);
        }
        // 订阅没写 tun 的，补上：不然没有流量进内核，界面写着已连接，实际全部直连。
        // 在加用户的规则之前：它们排在识别域名之后、下面补的几条之前
        if (usesTun && !singBox.inbounds.any((i) => i is TunInbound)) {
          _addTun(singBox, await _templateTun());
        }
        _complete(singBox, restrict: restrict, usesTun: usesTun);
        // 走不走代理按用户选着的节点看，所以先恢复它们。做两遍：外层分组能换成哪个，
        // 要看里层分组去掉用不了的、换过以后走不走代理
        final List<SelectorOutbound> unset = _restoreSelected(singBox, entry.id);
        for (int i = 0; i < 2; i++) {
          _leaveOut(singBox, unusable);
          _avoidDirect(singBox, unset);
        }
        _fillFinal(singBox);
        await _mergeRules(singBox, entry.id);
        await _mergeLog(singBox);
        await _mergeGlobalSettings(singBox, entry);
        await _mergeExperimental(singBox);
        await _mergeInbounds(singBox);
        await _mergeRuleSetFallback(singBox);

        // 写入到配置文件
        await _writeUsingConfig(singBox, entry);
        _mergedSelection = selection;
      }
    }
  }

  /// 生效的配置里没有当前模式要用的入口时，返回原因；有，或者看不出来时返回 null。
  ///
  /// 换模式以后合并没有成功的，配置还是另一个模式的那一份：这样连上，界面写着已连接，流量却不进内核。
  /// 没有时先重写一次再看。
  static Future<String?> missingInbound() async {
    if (await _missingInbound() == null) return null;
    try {
      await merge();
    } catch (error) {
      AppLogger.w('重写生效的配置失败', tag: 'MergeSingboxConfig', error: error);
    }
    return _missingInbound();
  }

  static Future<String?> _missingInbound() async {
    try {
      // 不解析整份：节点多时要在界面线程上停几十毫秒。没读到结尾的是正在写，看不出来
      final String config = (await (await CoreStorage().getUsingConfig()).readAsString()).trimRight();
      final String type = _kernelRunsAsService && CsSettingsStorage().proxyMode == ProxyMode.systemProxy
          ? InboundType.mixed
          : InboundType.tun;
      return !config.endsWith('}') || config.contains('"type":"$type"') ? null : 'no $type inbound in the config';
    } catch (error) {
      AppLogger.w('核对生效的配置时读不到它，照常连接', tag: 'MergeSingboxConfig', error: error);
      return null;
    }
  }

  /// 界面记着的、这个订阅选着的节点；和上次写配置时用的比较，看有没有换过。
  static Object _selectionOf(int profileId) {
    final settings = SettingsStorage();
    final last = settings.lastUsedFor(profileId);
    return (profileId, jsonEncode(settings.everSelectedOutboundsFor(profileId)), last?.node, last?.group);
  }

  /// 上次写配置时用的 [_selectionOf]；这次启动以后还没有写过时为 null。
  static Object? _mergedSelection;

  /// 连接前调用：写配置以后又换过节点的，重写一次，见 [_restoreSelected]。
  ///
  /// 只在 [_kernelRunsAsService] 为真的平台需要：升级 App 时旧的内核还在运行，它没开缓存，
  /// 在它上面换的节点只有界面记着。别的平台上内核总是自己记着。
  static Future<void> refreshSelected() async {
    if (!_kernelRunsAsService) return;
    final int? profileId = sl<ProfileRepository>().selectedProfileId;
    if (profileId != null && _selectionOf(profileId) != _mergedSelection) await merge();
  }

  /// 把界面记着的节点写成各个手动选择组的默认成员。
  ///
  /// 内核先用自己缓存里记着的，没有时才用默认成员。缓存里可能没有：升级前的内核没开缓存、
  /// 缓存文件没了。那时回到订阅写的默认成员（没写时是第一个），它是直连时流量就不走代理了。
  ///
  /// 返回没有可恢复的组，由 [_avoidDirect] 换：选着的节点已经不在组里的，和没选过的主页显示的那个组。
  static List<SelectorOutbound> _restoreSelected(SingBox singBox, int profileId) {
    final Map<String, SelectorOutbound> selectors = {
      for (final outbound in singBox.outbounds.whereType<SelectorOutbound>()) outbound.tag: outbound,
    };
    // 没有手动选择组就没有可写的；一个组都没有时 defaultGroup 会抛错，配置写不出来
    if (selectors.isEmpty) return const [];
    // 界面上选不了直连：记着直连，是内核自己在用
    bool isDirect(String? node) => singBox.outbounds.any((outbound) => outbound is DirectOutbound && outbound.tag == node);
    final settings = SettingsStorage();
    final Map<String, String>? saved = settings.everSelectedOutboundsFor(profileId);
    Map<String, String> selected = saved ?? const {};
    if (selected.isEmpty) {
      // 旧版本只记了主页写的那个节点和它所在的组
      if (settings.lastUsedFor(profileId) case (
        :final String node,
        :final group,
        mode: _,
      ) when !isDirect(node)) {
        final String top = singBox.defaultGroup;
        selected = {...?_pathTo(group ?? top, top, selectors), group ?? top: node};
        // 那一份只有一个订阅的，换到别的订阅就没了
        if (saved == null) settings.rememberSelectedOutbounds(profileId, selected);
      }
    }
    // 主页显示的那个组记着直连的，不算选过：旧版本连着时升级，打开 App 时旧内核还在用直连，记下的就是它
    final SelectorOutbound? main = selectors[singBox.defaultGroup];
    if (isDirect(selected[main?.tag])) selected = {...selected}..remove(main?.tag);
    final List<SelectorOutbound> gone = [];
    for (final MapEntry(key: tag, value: node) in selected.entries) {
      final SelectorOutbound? selector = selectors[tag];
      if (selector == null) continue;
      selector.outbounds?.contains(node) == true ? selector.default_ = node : gone.add(selector);
    }
    // 主页显示的那个组，没选过、订阅也没写默认成员时一样换。别的组把直连排在第一位常常是有意的，不动
    if (main != null && !selected.containsKey(main.tag) && (main.default_ ?? '').isEmpty) gone.add(main);
    return gone;
  }

  /// [unset] 里默认成员不走代理的组，换成组里第一个走代理的。
  static void _avoidDirect(SingBox singBox, List<SelectorOutbound> unset) {
    final List<SelectorOutbound> gone = [...unset];
    final Map<String, Outbound> byTag = {for (final outbound in singBox.outbounds) outbound.tag: outbound};
    // 上面一层要不要换，看下面一层换过以后的：换过一组就从头再看一遍。换过的不再看，有同名的出站时也会结束
    while (true) {
      final int index = gone.indexWhere(
        (s) => !_usesProxy(s.tag, byTag) && s.outbounds?.any((tag) => _usesProxy(tag, byTag)) == true,
      );
      if (index < 0) break;
      final SelectorOutbound selector = gone.removeAt(index);
      selector.default_ = selector.outbounds!.firstWhere((tag) => _usesProxy(tag, byTag));
    }
  }

  /// 从 [from] 组一路选到 [target] 组的最短一条路：经过的各组 → 要选着的成员。到不了时为 null。
  static Map<String, String>? _pathTo(String target, String from, Map<String, SelectorOutbound> selectors) {
    final Map<String, Map<String, String>> paths = {from: const {}};
    final List<String> queue = [from];
    for (int i = 0; i < queue.length && !paths.containsKey(target); i++) {
      for (final String member in selectors[queue[i]]?.outbounds ?? const []) {
        if (paths.containsKey(member)) continue;
        paths[member] = {...paths[queue[i]]!, queue[i]: member};
        queue.add(member);
      }
    }
    return paths[target];
  }

  /// 用户的「直连」规则指向哪个出站：叫 direct 的，没有时是第一个直连出站。
  static String? _directTag(SingBox singBox) =>
      (singBox.outbounds.firstWhereOrNull((outbound) => outbound.tag == OutboundType.direct) ??
              singBox.outbounds.firstWhereOrNull((outbound) => outbound is DirectOutbound && outbound.tag.isNotEmpty))
          ?.tag;

  /// 走 [tag] 的流量是不是经过代理：手动选择组看默认成员，自动选择组有一个成员经过就算。
  static bool _usesProxy(String tag, Map<String, Outbound> byTag, [Set<String> seen = const {}]) {
    if (seen.contains(tag)) return false;
    bool uses(String member) => _usesProxy(member, byTag, {...seen, tag});
    return switch (byTag[tag]) {
      DirectOutbound() || BlockOutbound() => false,
      SelectorOutbound(:final default_, :final outbounds) => uses(default_ ?? outbounds?.firstOrNull ?? ''),
      UrltestOutbound(:final outbounds) => outbounds?.any(uses) ?? false,
      // 节点；不在出站里的是 endpoint（WireGuard 等）
      _ => true,
    };
  }

  /// 要告诉用户跳过了的节点：导入时去掉的，加上这个平台的内核用不了的（见 [_restrictSubscription]）。
  static List<SkippedOutbound> skippedNodes(SubscriptionFetchResult result) => [
    ...result.skippedOutbounds,
    if (_kernelRunsAsService)
      for (final Object? raw in [
        ...result.singBox.outbounds.whereType<UnknownOutbound>().map((outbound) => outbound.raw),
        if (result.singBox.unknownSections['endpoints'] case final List<dynamic> endpoints) ...endpoints,
      ])
        if (raw case {'tag': final String tag, 'type': final String type})
          SkippedOutbound(tag: tag, type: type, reason: 'not supported on this platform'),
  ];

  /// 去掉这个平台的内核用不了的节点以后，一个能用的都不剩。订阅本来就只有直连的不算。
  static bool noUsableNodes(SubscriptionFetchResult result) =>
      _kernelRunsAsService &&
      skippedNodes(result).isNotEmpty &&
      result.singBox.outbounds.every(
        (outbound) =>
            outbound is UnknownOutbound ||
            outbound is DirectOutbound ||
            outbound is BlockOutbound ||
            outbound is SelectorOutbound ||
            outbound is UrltestOutbound,
      );

  /// 导入、更新订阅时交给内核检查的，是连接时内核会拿到的那一份：订阅的原文里有些写法连接时会去掉，
  /// 直接检查会拦下能用的订阅。
  ///
  /// 只含订阅的内容。用户自己的规则、模式和端口有错不是订阅的错，不放进来；连接时由 App 决定的几项
  /// 换成固定的值。
  ///
  /// 要用的数据取不到时返回 null，这次不检查。
  static Future<KernelInput?> kernelInput() async {
    try {
      final bool restrict = _kernelRunsAsService;
      return _kernelInput(
        restrict: restrict,
        templateTun: restrict ? await _templateTun() : null,
        keepLog: SettingsStorage().logLevel == null,
        tunStack: await resolveTunStack(),
      );
    } catch (error) {
      AppLogger.w('取不到检查订阅要用的数据，不检查', tag: 'MergeSingboxConfig', error: error);
      return null;
    }
  }

  // 返回的函数在 isolate 里运行：单独写成一个函数，只带上这几个参数。
  // 已有的出站不能增删、换位置：内核报错按下标指明是哪一个
  static KernelInput _kernelInput({
    required bool restrict,
    required TunInbound? templateTun,
    required bool keepLog,
    required String? tunStack,
  }) => (config) {
    final SingBox singBox = _readSubscription(config, restrict: restrict);
    if (restrict) _leaveOut(singBox, _restrictSubscription(singBox, templateTun, usesTun: true));
    _complete(singBox, restrict: restrict, usesTun: true);
    _fillFinal(singBox);
    if (!keepLog) singBox.log = null;
    for (final outbound in singBox.outbounds.whereType<UrltestOutbound>()) {
      outbound.url = FlutterSingBoxConstants.defaultTestUrl;
    }
    (singBox.experimental ??= ExperimentalOptions()).clashApi = _clashApi(9090);
    singBox.inbounds = applyModeToInbounds(singBox.inbounds, ProxyMode.tun, 7890, isDesktop: false);
    // 安卓的服务启动内核时，第一个 tun 的 auto_redirect 按 App 的设置（默认关）覆盖
    final TunInbound? tun = singBox.inbounds.whereType<TunInbound>().firstOrNull;
    if (!restrict && tun?.autoRedirect == true) tun!.autoRedirect = false;
    final Map<String, dynamic> result = singBox.toJson();
    applyTunStack(result, tunStack);
    return result;
  };

  /// 读订阅的配置，去掉内核不接受和不该由订阅决定的键。改动 [json]。
  static SingBox _readSubscription(Map<String, dynamic> json, {required bool restrict}) {
    _dropStrayActionKeys(json);
    if (restrict) _withoutDialOverrides(json);
    final SingBox singBox = SingBox.fromJson(json);
    for (final selector in singBox.outbounds.whereType<SelectorOutbound>()) {
      // 空的等于没写
      if (selector.default_?.isEmpty == true) selector.default_ = null;
    }
    return singBox;
  }

  /// `reject`、`route-options` 这两种规则动作各自认得的参数：路由规则的，DNS 规则的。
  static const Map<String, Map<String, Set<String>>> _strictActions = {
    'route': {
      'reject': {'method', 'no_drop'},
      'route-options': {
        'override_address', 'override_port', 'network_strategy', 'fallback_delay', //
        'udp_disable_domain_unmapping', 'udp_connect', 'udp_timeout', 'tls_fragment',
        'tls_fragment_fallback_delay', 'tls_record_fragment', 'tls_spoof', 'tls_spoof_method',
      },
    },
    'dns': {
      'reject': {'method', 'no_drop'},
      'route-options': {
        'timeout', 'strategy', 'disable_cache', 'disable_optimistic_cache', 'rewrite_ttl', //
        'client_subnet', 'remove_client_subnet',
      },
    },
  };

  /// 全部规则动作的参数：上面这些，加上只有别的动作才有的。不在里面的键是匹配条件。
  static final Set<String> _actionKeys = {
    for (final actions in _strictActions.values) ...actions.values.expand((keys) => keys),
    'outbound', 'server', 'speculative', 'sniffer', 'tag', 'rcode', 'answer', 'ns', 'extra', //
  };

  /// 原地去掉 `reject`、`route-options` 规则里属于别的动作的参数。
  ///
  /// sing-box 1.14.9 及以前忽略它们，1.14.10 起拒收整份配置。已经存下的订阅里也有，
  /// 所以每次合并都做。
  static void _dropStrayActionKeys(Map<String, dynamic> json) {
    for (final MapEntry(key: section, value: actions) in _strictActions.entries) {
      final Object? part = json[section];
      final Object? rules = part is Map ? part['rules'] : null;
      if (rules is! List) continue;
      for (final rule in rules.whereType<Map<String, dynamic>>()) {
        final Set<String>? known = actions[rule['action']];
        if (known == null) continue;
        rule.removeWhere((key, _) => _actionKeys.contains(key) && !known.contains(key));
      }
    }
  }

  /// 顶层段里，生成模型之外仍保留的段：http_clients（模板用它给规则集下载指定
  /// HTTP 客户端）和 ntp（保留时间同步，不写系统时钟，见 [_restrictSubscription]）。
  static const Set<String> _keptUnknownSections = {'http_clients', 'ntp'};

  /// 拨号与监听字段里让内核进入别的网络命名空间（netns）、连接指定 Unix
  /// socket 并交出套接字（protect_path）的键，任何位置都去掉。
  static const Set<String> _droppedDialKeys = {'netns', 'protect_path'};

  /// 系统服务启动内核前的配置检查要求部分对象（如 ntp）的键是小写 ASCII。
  static final RegExp _plainKey = RegExp(r'^[a-z0-9_]+$');

  /// 和 ASCII 键名比较用的形式。内核解码字段名不区分大小写，除大小写外还把
  /// ſ（U+017F）当作 s、K（U+212A）当作 k；Dart 的 toLowerCase 已把 K 转成 k。
  static String _asciiFold(String key) =>
      key.toLowerCase().replaceAll('\u017F', 's');

  /// 原地去掉 [json] 里任何位置的 [_droppedDialKeys]。
  static void _withoutDialOverrides(Object? json) {
    if (json is Map<String, dynamic>) {
      json.removeWhere(
        (key, _) => _droppedDialKeys.contains(_asciiFold(key)),
      );
      json.values.forEach(_withoutDialOverrides);
    } else if (json is List) {
      json.forEach(_withoutDialOverrides);
    }
  }

  /// 订阅只决定节点、DNS 和路由，其余部分由 App 决定。只在
  /// [_kernelRunsAsService] 为真的平台做。
  ///
  /// 原生 sing-box JSON 订阅不经过模板，插件按原样保留未建模的顶层段、出站
  /// 和入站。内核由系统服务以 LocalSystem / root 身份启动时，订阅里的日志文件、
  /// 缓存文件路径会让内核以这个身份在指定位置建文件，未建模的段和出站可能
  /// 启动外部程序或打开端口。所以合并时：
  /// - 读入前去掉任何位置的 netns、protect_path（[_withoutDialOverrides]）；
  /// - 顶层只保留生成模型里的段和 [_keptUnknownSections]；ntp 不写系统时钟，
  ///   不是对象时整段去掉，键名不是小写 ASCII 的去掉；
  /// - 日志不写到文件；
  /// - experimental 只保留缓存设置，缓存总是打开，文件用内核工作目录下的默认位置，
  ///   clash_api 由 [_mergeExperimental] 写入；
  /// - 入站只保留第一个 tun 和第一个 mixed（App 只有一个隧道和一个本地代理
  ///   端口，模式只作用于第一个）；两者都只保留 tag，其余字段由 App 决定：
  ///   tun 的取值与插件模板相同（[templateTun]，订阅没有 tun 时为 null），
  ///   订阅给的主机路由表、路由规则、防火墙重定向等参数不进生效配置；
  ///   mixed 只监听本机，端口由 [applyModeToInbounds] 注入；
  /// - 未建模类型的出站原位换成同 tag 的 block 出站（tag 不是字符串的换成
  ///   tag 为空的 block：位置不变，后面出站的下标和内核按下标起的 tag 不变；
  ///   它在首位且没有 `route.final` 时，默认出站仍是这个 block）；
  /// - 顶层 `endpoints` 段去掉
  ///   后，每个 endpoint 在出站列表末尾追加一个 block 出站，不带 endpoint 的
  ///   原始字段。block 的 tag 与内核给 endpoint 起的 tag 一致：tag 是非空字符
  ///   串时用它，缺省或为空时用 endpoint 在 `endpoints` 里的下标（与 sing-box
  ///   一致）；tag 是其他类型的（内核不接受）和与现有出站重名的（tag 为空的
  ///   出站按它在出站列表里的下标算）不追加。分组成员、selector 默认值、
  ///   `route.final`、规则和 detour 里对它们的引用因此都还能解析：经占位的
  ///   连接被拒绝，不会因引用丢失而回落到首个出站或 direct。
  ///
  /// 返回换成了占位的出站和 endpoint 的 tag，由 [_leaveOut] 从分组的成员里去掉。
  ///
  /// DNS 服务器经 `endpoint`、`service` 字段引用被去掉的 endpoint 或 service
  /// 时（tailscale、resolved 等类型），引用无法解析，内核报错、不启动。
  ///
  /// 由模板生成的配置本来就在这个范围内，经过这一步不变。
  static Set<String> _restrictSubscription(SingBox singBox, TunInbound? templateTun, {required bool usesTun}) {
    final Object? endpoints = singBox.unknownSections['endpoints'];
    singBox.unknownSections
        .removeWhere((key, _) => !_keptUnknownSections.contains(key));
    final Object? ntp = singBox.unknownSections['ntp'];
    if (ntp is Map<String, dynamic>) {
      ntp.removeWhere(
        (key, _) =>
            !_plainKey.hasMatch(key) || _asciiFold(key) == 'write_to_system',
      );
    } else {
      singBox.unknownSections.remove('ntp');
    }
    singBox.log?.output = null;
    // 内核只在缓存开着时记下各分组选着的节点（安卓上总是开着）。不记的话，重启内核后
    // 回到分组的默认成员（没写时是第一个），它是直连时流量就不走代理了。
    // 订阅没开缓存时只打开它，不带上订阅里别的缓存设置：那些会存下访问过的域名
    final CacheFileOptions? cacheFile = singBox.experimental?.cacheFile;
    singBox.experimental = ExperimentalOptions()
      ..cacheFile = ((cacheFile?.enabled == true ? cacheFile! : (CacheFileOptions()..cacheId = cacheFile?.cacheId))
        ..enabled = true
        ..path = null);
    final List<Inbound> inbounds = [];
    bool hasTun = false;
    bool hasMixed = false;
    for (final inbound in singBox.inbounds) {
      switch (inbound) {
        case TunInbound(:final tag, :final address) when !hasTun:
          hasTun = true;
          // 没有地址的也算只有 IPv4：旧写法的地址在导入时没有读进来，不知道原来有没有 IPv6
          if (usesTun && !'$address'.contains(':')) _onlyIpv4Sites(singBox);
          inbounds.add(
            TunInbound.fromJson({...templateTun!.toJson(), 'tag': tag}),
          );
        case MixedInbound(:final tag) when !hasMixed:
          hasMixed = true;
          inbounds.add(MixedInbound(tag: tag)..listen = '127.0.0.1');
        default:
          break;
      }
    }
    singBox.inbounds = inbounds;
    final Set<String> unusable = {
      for (final outbound in singBox.outbounds)
        if (outbound case UnknownOutbound(raw: {'tag': final String tag})) tag,
    };
    singBox.outbounds = <Outbound>[
      for (final outbound in singBox.outbounds)
        if (outbound is! UnknownOutbound)
          outbound
        else
          BlockOutbound(
            tag: switch (outbound.raw['tag']) {
              final String tag => tag,
              _ => '',
            },
          ),
    ];
    // tag 缺省或为空的出站和 endpoint，内核用它在各自列表里的下标作 tag。
    final Set<String> tags = {
      for (final (i, outbound) in singBox.outbounds.indexed)
        outbound.tag.isEmpty ? '$i' : outbound.tag,
    };
    if (endpoints is List) {
      for (final (i, endpoint) in endpoints.indexed) {
        Object? tag = endpoint is Map ? endpoint['tag'] : null;
        if (tag == null || tag == '') tag = '$i';
        if (tag is String && tags.add(tag)) {
          singBox.outbounds.add(BlockOutbound(tag: tag));
          unusable.add(tag);
        }
      }
    }
    return unusable;
  }

  /// 分组里去掉用不了的 [tags]，免得选着它、连上却不能上网。去掉后没有走代理的成员的分组不动：
  /// 宁可连不上，也不改走直连。
  static void _leaveOut(SingBox singBox, Set<String> tags) {
    final Map<String, Outbound> byTag = {for (final outbound in singBox.outbounds) outbound.tag: outbound};
    // 分组可以套分组：去掉过就从头再看一遍
    for (bool changed = true; changed;) {
      changed = false;
      for (final group in singBox.outbounds) {
        final List<String> members = group.groupOutbounds ?? const [];
        final List<String> rest = [...members.where((tag) => !tags.contains(tag))];
        if (rest.length == members.length) continue;
        final String? proxied = rest.firstWhereOrNull((tag) => _usesProxy(tag, byTag));
        if (proxied == null) continue;
        changed = true;
        switch (group) {
          case SelectorOutbound():
            if (tags.contains(group.default_ ?? members.first)) group.default_ = proxied;
            group.outbounds = rest;
          case UrltestOutbound():
            group.outbounds = rest;
          default:
        }
      }
    }
  }

  /// 订阅的 tun 只有 IPv4 地址，换成 App 的取值以后有了 IPv6：网站只查 IPv4 地址，不然程序拿真实的
  /// IPv6 地址连，没有 IPv6 的节点打不开。tun 的 IPv6 留着：没有它，这部分流量不进内核，直接出去了。
  ///
  /// 用虚拟地址的不用改：域名交给节点，由节点查。
  static void _onlyIpv4Sites(SingBox singBox) {
    final dns = singBox.dns;
    if (dns.strategy == 'ipv6_only' || dns.servers?.any((server) => server is FakeipDNSServer) == true) return;
    dns.strategy = 'ipv4_only';
    // 节点自己的地址不受这个限制：有的只有 IPv6
    final Object resolver = singBox.route.defaultDomainResolver ?? _nodeResolver(singBox);
    singBox.route.defaultDomainResolver = {
      'strategy': 'prefer_ipv4',
      if (resolver is Map<String, dynamic>) ...resolver else 'server': resolver,
    };
  }

  /// 订阅没写查节点地址用哪个 DNS 时用的：只有一个就是它，有几个时用系统的（有的要经过节点，有的只认几个域名）。
  static String _nodeResolver(SingBox singBox) {
    const String local = 'app-local';
    final List<DNSServer> servers = [...?singBox.dns.servers];
    if (servers.length == 1) return servers.single.tag;
    if (!servers.any((server) => server.tag == local)) {
      singBox.dns.servers = [...servers, LocalDNSServer(tag: local)];
    }
    return local;
  }

  /// 内核按订阅分开记选着的节点：记在一起的话，两个订阅有同名分组时，会用上在另一个里选的，还互相盖掉。
  ///
  /// 从旧版本升级时已有的订阅除外：那时各分组选着的节点和出站模式只有内核记着，而且记在一起，
  /// 分开的话就丢了。它们照旧共用那一份。
  static void _splitCache(SingBox singBox, int profileId, {required bool restrict}) {
    final bool shared = SettingsStorage().sharedCacheProfiles?.contains(profileId) ?? false;
    // 由系统服务启动的内核，订阅没开缓存时以前没有记过；别的平台上总是记着
    if (shared && (!restrict || singBox.experimental?.cacheFile?.enabled == true)) return;
    ((singBox.experimental ??= ExperimentalOptions()).cacheFile ??= CacheFileOptions()).cacheId = 'profile-$profileId';
  }

  static final RegExp _absolutePath = RegExp(r'^(/|[A-Za-z]:[\\/]|\\\\)');

  /// 内核已经不认的入站字段，有一个就拒收整份配置。tun 和 mixed 的在读入时就去掉了。
  static const Set<String> _removedInboundKeys = {
    'sniff', 'sniff_timeout', 'sniff_override_destination', 'domain_strategy', 'udp_disable_domain_unmapping', //
  };

  /// 原生 sing-box 订阅不经过模板，给别的环境写的也有。补上订阅没写、但连接要用的，去掉会让内核
  /// 起不来的；订阅写明了的不改。三个平台都做，模板生成的配置本来就齐全，经过这一步不变。
  static void _complete(SingBox singBox, {required bool restrict, required bool usesTun}) {
    // 写给路由器或电脑的绝对路径，在别的设备上打不开
    final CacheFileOptions? cache = singBox.experimental?.cacheFile;
    if (_absolutePath.hasMatch(cache?.path ?? '')) cache!.path = null;
    if (_absolutePath.hasMatch(singBox.log?.output ?? '')) singBox.log!.output = null;

    for (final inbound in singBox.inbounds) {
      switch (inbound) {
        // 系统代理由 App 管；内核没有权限改，会启动失败
        case MixedInbound():
          inbound.setSystemProxy = null;
        case UnknownInbound(:final raw):
          raw.removeWhere((key, _) => key == 'set_system_proxy' || _removedInboundKeys.contains(key));
        case TunInbound():
          inbound.autoRoute ??= true;
          // 旧写法 inet4_address、inet6_address 的地址在导入时没有读进来，没有地址建不起隧道。
          // 只补 IPv4（与插件模板相同）：不知道原来有没有 IPv6
          if (inbound.address case null || []) inbound.address = ['172.19.0.1/30'];
      }
    }

    final route = singBox.route;
    if (usesTun) {
      // 不按网卡出去的话，连节点的流量会绕回 tun
      if (route.defaultInterface == null) route.autoDetectInterface ??= true;
      // 进 tun 的连接只有 IP
      if (route.rules?.any((rule) => rule.action == RuleAction.sniff) != true) {
        route.rules = [Rule.fromJson({'action': RuleAction.sniff}), ...?route.rules];
      }
    }
    // Windows 的内核在有几个 DNS、又没写这一项时拒绝启动
    if (restrict && route.defaultDomainResolver == null && (singBox.dns.servers?.length ?? 0) > 1) {
      route.defaultDomainResolver = _nodeResolver(singBox);
    }
  }

  /// 没写 `route.final` 时内核用第一个出站，它可能是直连；主页显示和切换的是第一个分组，改用它。
  /// 第一个出站不是直连、那个分组却不走代理的不改：那样反而改走直连了。
  static void _fillFinal(SingBox singBox) {
    if ((singBox.route.final_ ?? '').isNotEmpty || singBox.groups.isEmpty) return;
    final Map<String, Outbound> byTag = {for (final outbound in singBox.outbounds) outbound.tag: outbound};
    final String main = singBox.defaultGroup;
    if (_usesProxy(main, byTag) || singBox.outbounds.first is DirectOutbound) singBox.route.final_ = main;
  }

  /// 插件模板里的第一个 tun 入站。内核由系统服务启动时，tun 的取值以它为准；
  /// 桌面 tun 模式下的 interface_name 由 [applyModeToInbounds] 写入。
  /// 模板里没有 tun 入站时抛 [StateError]，不写出缺少取值的 tun。
  static Future<TunInbound> _templateTun() async {
    final Object? template = jsonDecode(
      await rootBundle.loadString(FlutterSingBoxConstants.templateConfig),
    );
    final TunInbound? tun = SingBox.fromJson(template as Map<String, dynamic>)
        .inbounds
        .whereType<TunInbound>()
        .firstOrNull;
    if (tun == null) {
      throw StateError('插件模板缺少 tun 入站：${FlutterSingBoxConstants.templateConfig}');
    }
    return tun;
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
    // 订阅的直连出站不一定叫 direct，也可能没有
    if (appendRules.any((entry) => entry.target == 'direct') && _directTag(singBox) == null) {
      singBox.outbounds = [...singBox.outbounds, DirectOutbound(tag: OutboundType.direct)];
    }
    for (final entry in appendRules) {
      if (!_supportsProcessRules && isProcessRule(entry.ruleType)) {
        continue;
      }
      final Map<String, dynamic> condition = _ruleCondition(entry);
      final String? group = ruleTargetGroup(entry.target);
      Map<String, dynamic>? ruleMap;
      if (entry.target == 'direct') {
        ruleMap = {
          'outbound': _directTag(singBox),
          ...condition,
        };
      } else if (entry.target == 'reject') {
        ruleMap = {
          'action': RuleAction.reject,
          ...condition,
        };
      } else if (entry.target == 'match' || group != null) {
        ruleMap = {
          'action': RuleAction.route,
          ...isProcessRule(entry.ruleType) ? _exceptLanAndDns(condition) : condition,
          // 指定的组不在订阅里了就走默认代理组；组回来后下次合并又走它
          'outbound': singBox.usableGroupTags.contains(group)
              ? group
              : singBox.ruleDefaultGroup ??
                    (throw StateError('配置中不存在任何带成员的代理分组（selector/urltest）')),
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

  /// 一条规则的匹配条件。按程序匹配的两种写成正则，见 [processRuleRegex]；其余原样用规则类型当字段名。
  static Map<String, dynamic> _ruleCondition(AppendRuleEntry entry) => isProcessRule(entry.ruleType)
      ? {
          'process_path_regex': [processRuleRegex(entry.ruleType, entry.value)],
        }
      : {
          entry.ruleType: [_typedRuleValue(entry)],
        };

  /// 给匹配条件加上「目标不是局域网地址，也不是 DNS 查询」。
  ///
  /// 按程序的规则匹配这个程序的全部连接，又排在配置的 DNS 接管和「局域网直连」前面。不加这两条，
  /// 走代理的浏览器打不开路由器、NAS 的页面；程序自己发往公网 DNS 的查询也会进代理，
  /// 节点不支持 UDP 时解析不了域名。这两种连接交给后面的规则。
  static Map<String, dynamic> _exceptLanAndDns(Map<String, dynamic> condition) => {
    'type': 'logical',
    'mode': 'and',
    'rules': [
      condition,
      {'ip_is_private': true, 'invert': true},
      {'protocol': 'dns', 'invert': true},
    ],
  };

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
    await file.parent.create(recursive: true);
    // Android 17 及以上隧道改用 gvisor 协议栈，订阅自带的也换掉：system / mixed 的 TCP 转发
    // 会被系统的本地网络保护拦住（见 tun_stack.dart）
    final Map<String, dynamic> config = singBox.toJson();
    applyTunStack(config, await resolveTunStack());
    final json = jsonEncode(config);
    if (io.Platform.isWindows) {
      // 内核正在读这个文件时，Windows 不让改名覆盖
      await file.writeAsString(json);
    } else {
      // 写完再替换：进程可能中途被系统结束，不留下半截文件。
      // 用同步的：几次合并可能同时在跑，不让它们交叉写同一个临时文件
      io.File('${file.path}.tmp')
        ..writeAsStringSync(json)
        ..renameSync(file.path);
    }
    // 三个键均为 best-effort 交接写:失败只记日志,不阻断 merge(原生侧按它们定位配置)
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
    try {
      // 通知栏「下一个节点」在这个组里换
      CoreStorage().setDefaultGroup(singBox.defaultGroup);
    } catch (error) {
      AppLogger.w('写入 default_group 交接键失败(忽略)', tag: 'MergeSingboxConfig', error: error);
    }
  }

  static ClashAPIOptions _clashApi(int port) => ClashAPIOptions()
    ..externalController = '127.0.0.1:$port'
    // 不写时内核允许任何来源
    ..accessControlAllowOrigin = ['http://127.0.0.1'];

  static Future<void> _mergeExperimental(SingBox singBox) async {
    // 生成模型无参构造，字段构造后级联赋值。
    // 不配置 external_ui（issue #21）：sing-box 的 clash api 监听前会同步下载网页面板
    // （仅 ui 目录为空时，走默认出站），弱网首连时把 Clash API 推迟 10 秒以上；
    // App 内无任何面板使用入口，去掉后首次连接少一次 GitHub 下载
    final ClashAPIOptions clashApi = _clashApi(CsSettingsStorage().getClashApiPort());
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
    // mixed 端口统一从设置注入（listenPort 只在 MixedInbound 判别子类上）。只给第一个：都用同一个端口，内核起不来
    final MixedInbound? mixed = result.whereType<MixedInbound>().firstOrNull;
    // 安卓：tun 让系统把流量发到这个端口的，跟着换
    final httpProxy = result.whereType<TunInbound>().firstOrNull?.platform?.httpProxy;
    if (mixed != null && httpProxy?.serverPort == mixed.listenPort) httpProxy?.serverPort = port;
    mixed?.listenPort = port;
    if (mode == ProxyMode.systemProxy && isDesktop) {
      // 系统代理模式: 移除 tun,避免 auto_route 接管全部流量使系统代理失效
      final String? tunTag = result.whereType<TunInbound>().firstOrNull?.tag;
      result.removeWhere((ib) => ib.type == InboundType.tun);
      // 订阅只写了 tun 的，补上系统代理要指向的入口：不然没有程序在听那个端口，全都打不开。
      // 沿用 tun 的 tag：订阅的规则按 tag 匹配入站，换了 tag 就都不命中
      if (!result.any((ib) => ib is MixedInbound)) {
        result.add(
          MixedInbound(tag: tunTag ?? 'mixed-in')
            ..listen = '127.0.0.1'
            ..listenPort = port,
        );
      }
    } else {
      // interfaceName 只在 TunInbound 判别子类上
      final tun = result.whereType<TunInbound>().firstOrNull;
      if (tun != null && isDesktop) {
        tun.interfaceName = 'Clash-Sing-Tun';
      }
    }
    return result;
  }

  /// 给没写 tun 的订阅补上 [tun]，连同它要的路由和 DNS。
  ///
  /// 这种订阅是给 mixed 入站写的：进来的连接带着域名，由节点解析。进 tun 的连接只有 IP，域名在
  /// 本机查；只补入站的话，按域名的规则不命中，订阅只写了本地 DNS 时还会拿到被改过的地址。
  static void _addTun(SingBox singBox, TunInbound tun) {
    tun.tag = 'app-tun';
    final String? mixed = singBox.inbounds.whereType<MixedInbound>().firstOrNull?.tag;
    singBox.inbounds = [tun, ...singBox.inbounds];

    final route = singBox.route;
    // 不按网卡出去的话，连节点的流量会绕回 tun
    route.autoDetectInterface = true;
    // 与模板一样：识别域名、由内核回答 DNS 查询、局域网直连
    final String? direct = singBox.outbounds.whereType<DirectOutbound>().firstOrNull?.tag;
    route.rules = [
      Rule.fromJson({'action': RuleAction.sniff}),
      Rule.fromJson({'protocol': ['dns'], 'action': RuleAction.hijackDns}),
      if (direct != null) Rule.fromJson({'ip_is_private': true, 'action': RuleAction.route, 'outbound': direct}),
      for (final rule in route.rules ?? const <Rule>[]) Rule.fromJson(_alsoFrom(tun.tag, mixed, rule.toJson())),
    ];

    // 存下 fakeip 和域名的对应：重连以后，别的程序还记着上一次查到的
    ((singBox.experimental ??= ExperimentalOptions()).cacheFile ??= CacheFileOptions())
      ..enabled = true
      ..storeFakeip = true;

    // 查域名时给 fakeip，连接时再换回域名，交给节点解析
    final dns = singBox.dns;
    final List<DNSServer> servers = [...?dns.servers];
    if (servers.any((server) => server is FakeipDNSServer)) return;
    // 节点的地址不能经过节点去查，也不能用订阅里只认几个域名的服务器
    const String local = 'app-local', fakeip = 'app-fakeip';
    route.defaultDomainResolver ??= local;
    dns.servers = [
      ...servers,
      LocalDNSServer(tag: local),
      FakeipDNSServer(tag: fakeip)
        ..inet4Range = '198.18.0.0/15'
        ..inet6Range = 'fc00::/18',
    ];
    // 不留订阅的：程序查的域名都给 fakeip，用不上；内核不让按记录类型匹配的规则和几种旧写法
    // （按结果里的地址匹配、strategy）放在一起，有一条就拒收整份配置
    dns.rules = [
      // 这两种记录里也有地址
      DNSRule.fromJson({'query_type': ['HTTPS', 'SVCB'], 'action': RuleAction.predefined, 'rcode': 'NOERROR'}),
      DNSRule.fromJson({'domain_suffix': ['lan', 'local'], 'action': RuleAction.route, 'server': local}),
      DNSRule.fromJson({'query_type': ['A', 'AAAA'], 'action': RuleAction.route, 'server': fakeip}),
    ];
  }

  /// 认 [mixed] 入站的规则，也认 [tun]：订阅给本地代理入口写的规则，流量改从 tun 进来了。
  static Map<String, dynamic> _alsoFrom(String tun, String? mixed, Map<String, dynamic> rule) => {
    ...rule,
    if (rule['inbound'] case final Object inbound when inbound == mixed || inbound is List && inbound.contains(mixed))
      'inbound': [if (inbound is List) ...inbound else inbound, tun],
    if (rule['rules'] case final List rules)
      'rules': [for (final Map<String, dynamic> nested in rules) _alsoFrom(tun, mixed, nested)],
  };

  static Future<void> _mergeInbounds(SingBox singBox) async {
    singBox.inbounds = applyModeToInbounds(
      singBox.inbounds,
      CsSettingsStorage().proxyMode,
      CsSettingsStorage().mixedPort,
      isDesktop: io.Platform.isWindows || io.Platform.isLinux,
    );
  }
}

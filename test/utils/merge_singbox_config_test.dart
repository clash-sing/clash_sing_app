import 'dart:convert';
import 'dart:io' show Directory, File;

import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/tun_stack.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../helpers/fake_path_provider.dart';

// 生成的判别子类构造仅收 tag，其余字段构造后级联赋值
List<Inbound> _sampleInbounds() => [
      TunInbound(tag: 'tun'),
      MixedInbound(tag: 'mixed')
        ..listen = '127.0.0.1'
        ..listenPort = 8890,
    ];

/// merge 全链路 fixture：必填四段齐备 + 一条既有 route 规则 +
/// selector/urltest 分组（match 规则兜底与测速 URL 覆盖均依赖它们）。
const kMergeConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"urltest","tag":"auto","outbounds":["direct"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],'
    '"route":{"rules":[{"domain":["preexisting.example"],"outbound":"direct"}]}}';

/// 带 sniff 动作的配置：自定义域名规则必须插在嗅探之后才能匹配到域名
/// （TUN 流量在 sniff 前只有目标 IP）。
const kMergeConfigWithSniffJson = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],'
    '"route":{"rules":[{"action":"sniff"},'
    '{"domain":["preexisting.example"],"outbound":"direct"}]}}';

/// 带两个 remote 规则集的配置：验证 merge 时给官方规则集注入本地兜底路径。
const kMergeConfigWithRuleSetsJson = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],'
    '"route":{"rules":[],"rule_set":['
    '{"tag":"geoip-cn","type":"remote","format":"binary",'
    '"url":"https://testingcf.jsdelivr.net/gh/SagerNet/sing-geoip@rule-set/geoip-cn.srs"},'
    '{"tag":"geosite-cn","type":"remote","format":"binary",'
    '"url":"https://testingcf.jsdelivr.net/gh/SagerNet/sing-geosite@rule-set/geosite-cn.srs"}'
    ']}}';

/// 在规则集 fixture 基础上可选地给 geoip-cn 预置 initial_path。
String _configWithRuleSets({String? geoipInitialPath}) {
  final config =
      jsonDecode(kMergeConfigWithRuleSetsJson) as Map<String, dynamic>;
  if (geoipInitialPath != null) {
    final ruleSets =
        ((config['route'] as Map<String, dynamic>)['rule_set'] as List<dynamic>);
    (ruleSets.first as Map<String, dynamic>)['initial_path'] = geoipInitialPath;
  }
  return jsonEncode(config);
}

ProfileEntry _entryOf(String name) => ProfileEntry(
      id: 0,
      userOrder: 0,
      name: name,
      url: 'https://example.com/$name',
    );

/// 从合并产物里取 urltest 出站的 url 字段（场景：测速 URL 回退链）。
String? _urltestUrl(Map<String, dynamic> merged) {
  for (final outbound in merged['outbounds'] as List<dynamic>) {
    final map = outbound as Map<String, dynamic>;
    if (map['type'] == OutboundType.urltest) return map['url'] as String?;
  }
  return null;
}

void main() {
  group('applyModeToInbounds', () {
    test('systemProxy 模式移除 tun,端口注入', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.systemProxy, 7890, isDesktop: true,
      );
      expect(result.any((e) => e.type == InboundType.tun), isFalse);
      expect(result.whereType<MixedInbound>().single.listenPort, 7890);
    });

    test('tun 模式保留 tun 并设 interfaceName', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.tun, 8890, isDesktop: true,
      );
      expect(result.whereType<TunInbound>().single.interfaceName, 'Clash-Sing-Tun');
      expect(result.whereType<MixedInbound>().single.listenPort, 8890);
    });

    test('移动端(isDesktop=false)tun 模式不设 interfaceName', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.tun, 8890, isDesktop: false,
      );
      expect(result.any((e) => e.type == InboundType.tun), isTrue);
      expect(result.whereType<TunInbound>().single.interfaceName, isNull);
    });
  });

  group('merge 全链路', () {
    late AppDatabase db;
    late Directory tmpDir;
    late ProfileRepository profileRepo;
    late AppendRuleRepository ruleRepo;

    setUp(() async {
      // merge 全链路依赖：MMKV 系存储换 Memory、path_provider 通道指到临时目录
      SettingsStorage.mockInit();
      CsSettingsStorage.mockInit();
      CoreStorage.mockInit();
      tmpDir = await Directory.systemTemp.createTemp('merge_singbox_config_test');
      mockPathProviderChannel(tmpDir.path);

      db = AppDatabase(NativeDatabase.memory());
      profileRepo = ProfileRepository(
        db: db,
        pathOf: testProfilePathOf(tmpDir.path),
      );
      ruleRepo = AppendRuleRepository(db: db);
      await profileRepo.ready;
      await ruleRepo.ready;
      sl.registerSingleton<ProfileRepository>(profileRepo);
      sl.registerSingleton<AppendRuleRepository>(ruleRepo);
    });

    tearDown(() async {
      sl.reset();
      await db.close();
      try {
        await tmpDir.delete(recursive: true);
      } catch (_) {}
    });

    /// 跑一次 merge 并把写出的 using_config.json 解析回 JSON Map。
    Future<Map<String, dynamic>> mergeAndRead() async {
      await MergeSingboxConfig.merge();
      final file = await CoreStorage().getUsingConfig();
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    }

    test('两层附加规则:订阅在前、全局在后、原规则殿后,构造字段正确', () async {
      final id = await profileRepo.addProfile(
        entry: _entryOf('订阅A'),
        configJson: kMergeConfigJson,
      );
      // 订阅层 2 条(position 0/1)+ 全局层 1 条(position 0)
      await ruleRepo.add(
        profileId: id,
        target: 'direct',
        ruleType: 'domain',
        value: 'sub-direct.example',
      );
      await ruleRepo.add(
        profileId: id,
        target: 'reject',
        ruleType: 'ip_cidr',
        value: '10.0.0.0/8',
      );
      await ruleRepo.add(
        profileId: null,
        target: 'match',
        ruleType: 'domain_keyword',
        value: 'global-match',
      );

      final merged = await mergeAndRead();
      final rules =
          (merged['route'] as Map<String, dynamic>)['rules'] as List<dynamic>;

      // 顺序:订阅 p0 → 订阅 p1 → 全局 p0 → 原有规则
      expect(rules.length, 4);
      final subP0 = rules[0] as Map<String, dynamic>;
      expect(subP0['domain'], ['sub-direct.example']);
      expect(subP0['outbound'], OutboundType.direct);
      expect(subP0.containsKey('action'), isFalse);

      final subP1 = rules[1] as Map<String, dynamic>;
      expect(subP1['ip_cidr'], ['10.0.0.0/8']);
      expect(subP1['action'], RuleAction.reject);
      expect(subP1.containsKey('outbound'), isFalse);

      final globalP0 = rules[2] as Map<String, dynamic>;
      expect(globalP0['domain_keyword'], ['global-match']);
      expect(globalP0['action'], RuleAction.route);
      // route.final 缺省 → 兜底首个带成员的分组 tag(selector "proxy")
      expect(globalP0['outbound'], 'proxy');

      final original = rules[3] as Map<String, dynamic>;
      expect(original['domain'], ['preexisting.example']);
    });

    test('数字型规则(port/source_port)落库为文本后合并仍写为数字', () async {
      final id = await profileRepo.addProfile(
        entry: _entryOf('订阅D'),
        configJson: kMergeConfigJson,
      );
      // 界面添加(传 int)与 LegacyMigrator(把旧 JSON 的 8080 toString)在 DB 里
      // 落成同一个状态:value 列是文本。sing-box 的 port/source_port 只接受
      // 数字,直接写 ["8080"] 会让整份配置被拒收(issue #24)。
      final portEntry = await ruleRepo.add(
        profileId: id,
        target: 'direct',
        ruleType: 'port',
        value: 8080,
      );
      final sourcePortEntry = await ruleRepo.add(
        profileId: null,
        target: 'reject',
        ruleType: 'source_port',
        value: 12345,
      );
      // 前置:确认落库的确实是字符串(bug 的输入形态),避免测试空转
      expect(portEntry.value, isA<String>());
      expect(sourcePortEntry.value, isA<String>());

      final merged = await mergeAndRead();
      final rules =
          (merged['route'] as Map<String, dynamic>)['rules'] as List<dynamic>;

      final portRule = rules[0] as Map<String, dynamic>;
      expect(portRule['port'], [8080]);
      expect((portRule['port'] as List<dynamic>).single, isA<int>());

      final sourcePortRule = rules[1] as Map<String, dynamic>;
      expect(sourcePortRule['source_port'], [12345]);
      expect(
        (sourcePortRule['source_port'] as List<dynamic>).single,
        isA<int>(),
      );
    });

    test('带 sniff 的配置:自定义规则插到嗅探动作之后', () async {
      final id = await profileRepo.addProfile(
        entry: _entryOf('订阅C'),
        configJson: kMergeConfigWithSniffJson,
      );
      await ruleRepo.add(
        profileId: id,
        target: 'reject',
        ruleType: 'domain_suffix',
        value: 'ctrip.com',
      );

      final merged = await mergeAndRead();
      final rules =
          (merged['route'] as Map<String, dynamic>)['rules'] as List<dynamic>;

      // 顺序:原始 sniff → 自定义规则 → 其余原始规则
      expect(rules.length, 3);
      expect((rules[0] as Map<String, dynamic>)['action'], RuleAction.sniff);
      final custom = rules[1] as Map<String, dynamic>;
      expect(custom['domain_suffix'], ['ctrip.com']);
      expect(custom['action'], RuleAction.reject);
      expect((rules[2] as Map<String, dynamic>)['domain'], ['preexisting.example']);
    });

    test('urltest 出站 url 按订阅回退链:profile 覆盖 → 全局 → 插件默认', () async {
      final id = await profileRepo.addProfile(
        entry: _entryOf('订阅B'),
        configJson: kMergeConfigJson,
      );

      // 分支 1:profile 定制值优先(即使全局也设了值)
      await profileRepo.updateProfile(
        profileRepo.getProfile(id)!.copyWith(testUrl: const Value('https://profile.test/204')),
      );
      SettingsStorage().testUrl = 'https://global.test/204';
      var merged = await mergeAndRead();
      expect(_urltestUrl(merged), 'https://profile.test/204');

      // 分支 2:profile 清空(null)回退全局设置
      await profileRepo.updateProfile(
        profileRepo.getProfile(id)!.copyWith(testUrl: const Value(null)),
      );
      merged = await mergeAndRead();
      expect(_urltestUrl(merged), 'https://global.test/204');

      // 分支 3:双空回退插件内置默认
      SettingsStorage().testUrl = null;
      merged = await mergeAndRead();
      expect(_urltestUrl(merged), FlutterSingBoxConstants.defaultTestUrl);
    });

    test('merge 后写交接键:selected_profile_name 为选中订阅名', () async {
      await profileRepo.addProfile(
        entry: _entryOf('选中订阅'),
        configJson: kMergeConfigJson,
      );
      await MergeSingboxConfig.merge();

      expect(CoreStorage.storage.getString('selected_profile_name'), '选中订阅');
      // using_config 目录键同点写入,产物文件确实落盘
      final file = await CoreStorage().getUsingConfig();
      expect(await file.exists(), isTrue);
      expect(CoreStorage.storage.getString('using_config'), file.parent.path);
    });

    group('隧道协议栈写进生效配置', () {
      // 订阅里有一个 tun 入站和一个 mixed 入站（测试宿主不是桌面形态，tun 入站保留）
      final withTun = jsonEncode(
        (jsonDecode(kMergeConfigJson) as Map<String, dynamic>)
          ..['inbounds'] = [
            {'type': 'tun', 'tag': 'tun', 'address': ['172.19.0.1/30'], 'auto_route': true},
            {'type': 'mixed', 'tag': 'mixed', 'listen': '127.0.0.1', 'listen_port': 8890},
          ],
      );

      tearDown(() => debugResolveTunStack = null);

      Map<String, dynamic> inboundOf(Map<String, dynamic> merged, String type) =>
          (merged['inbounds'] as List<dynamic>).firstWhere((i) => (i as Map)['type'] == type)
              as Map<String, dynamic>;

      test('该用 gvisor 的设备：落盘的 tun 入站带 stack=gvisor，mixed 入站不带', () async {
        debugResolveTunStack = () async => 'gvisor';
        await profileRepo.addProfile(entry: _entryOf('a17'), configJson: withTun);
        final merged = await mergeAndRead();
        expect(inboundOf(merged, 'tun')['stack'], 'gvisor');
        expect(inboundOf(merged, 'tun')['auto_route'], isTrue);
        expect(inboundOf(merged, 'mixed').containsKey('stack'), isFalse);
      });

      test('不指定协议栈的设备：落盘的配置里没有 stack', () async {
        debugResolveTunStack = () async => null;
        await profileRepo.addProfile(entry: _entryOf('a16'), configJson: withTun);
        final merged = await mergeAndRead();
        expect(inboundOf(merged, 'tun').containsKey('stack'), isFalse);
        expect(inboundOf(merged, 'mixed').containsKey('stack'), isFalse);
      });
    });

    /// 在测试存储根下预置内置规则集文件（merge 注入要求文件存在）。
    Future<Directory> createRuleSetFiles() async {
      final dir = Directory(p.join(tmpDir.path, 'rule-sets'));
      await dir.create(recursive: true);
      for (final name in RuleSetAssets.fileNames) {
        await File(p.join(dir.path, name)).writeAsBytes([1]);
      }
      return dir;
    }

    test('官方远端规则集缺少 initial_path 时注入内置绝对路径', () async {
      final ruleSetDir = await createRuleSetFiles();
      await profileRepo.addProfile(
        entry: _entryOf('规则集订阅'),
        configJson: kMergeConfigWithRuleSetsJson,
      );

      final merged = await mergeAndRead();
      final ruleSets =
          ((merged['route'] as Map<String, dynamic>)['rule_set'] as List<dynamic>)
              .cast<Map<String, dynamic>>();

      for (final tag in RuleSetAssets.fileNames) {
        final ruleSet = ruleSets.firstWhere(
          (e) => e['tag'] == tag.replaceAll('.srs', ''),
        );
        expect(
          ruleSet['initial_path'],
          p.join(ruleSetDir.path, tag),
          reason: '$tag 应注入本地兜底路径',
        );
      }
    });

    test('已有且文件有效的 initial_path 不被 merge 覆盖', () async {
      await createRuleSetFiles();
      final custom = File(p.join(tmpDir.path, 'custom.srs'));
      await custom.writeAsBytes([9]);
      await profileRepo.addProfile(
        entry: _entryOf('自定义兜底订阅'),
        configJson: _configWithRuleSets(geoipInitialPath: custom.path),
      );

      final merged = await mergeAndRead();
      final ruleSets =
          ((merged['route'] as Map<String, dynamic>)['rule_set'] as List<dynamic>)
              .cast<Map<String, dynamic>>();

      expect(ruleSets.first['initial_path'], custom.path);
    });
  });
}

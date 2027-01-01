import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/user_rule_item.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_group_picker.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/phase_announcer.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'dart:ui' show Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 只用读屏（TalkBack）的人听到的内容：名称要通顺、带语境；状态变了要播报。
void main() {
  final zh = lookupS(const Locale('zh'));
  const gb = 1024 * 1024 * 1024;
  final now = DateTime(2026, 11, 18, 12);

  /// 截获发给读屏的播报。
  List<String> captureAnnouncements(WidgetTester tester) {
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (message) async {
      final m = message as Map<dynamic, dynamic>;
      if (m['type'] == 'announce') said.add((m['data'] as Map<dynamic, dynamic>)['message'] as String);
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, null));
    return said;
  }

  // 有的部件一直在动（转圈、电源键的呼吸）：这时不等它停
  Future<void> pump(WidgetTester tester, Widget child, {bool settle = true}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  group('订阅块读成一句通顺的话', () {
    test('有流量、有到期日', () {
      final s = summarizeSubscription(usedBytes: (12.7 * gb).round(), totalBytes: 100 * gb, expireAt: DateTime(2027, 3, 1), now: now);
      expect(
        subscriptionSpoken(zh, name: '示例订阅', current: true, summary: s, tail: '42 个节点，上次更新 2026-11-17 09:30:00'),
        '示例订阅，当前，剩余流量 87.3 GB，共 100 GB，还有 103 天，2027-03-01 到期，42 个节点，上次更新 2026-11-17 09:30:00',
      );
    });

    test('不限量、长期', () {
      final s = summarizeSubscription(usedBytes: 5 * gb, totalBytes: 0, now: now);
      expect(subscriptionSpoken(zh, name: '甲', summary: s), '甲，流量不限量，没有到期日');
    });

    test('流量用完、已到期', () {
      final s = summarizeSubscription(usedBytes: 100 * gb, totalBytes: 100 * gb, expireAt: DateTime(2026, 11, 15), now: now);
      expect(subscriptionSpoken(zh, name: '甲', summary: s), '甲，流量已用完，共 100 GB，已到期，2026-11-15 到期');
    });

    test('今天到期', () {
      final s = summarizeSubscription(usedBytes: 0, totalBytes: 100 * gb, expireAt: DateTime(2026, 11, 18, 20), now: now);
      expect(subscriptionSpoken(zh, name: '甲', summary: s), endsWith('，今天到期'));
    });

    test('订阅没有提供信息；更新中、更新失败写在名字后面', () {
      expect(subscriptionSpoken(zh, name: '甲', summary: null, sync: SyncStatus.loading), '甲，正在更新订阅，这个订阅没有提供流量和到期信息');
      expect(subscriptionSpoken(zh, name: '甲', summary: null, sync: SyncStatus.error), '甲，更新失败，这个订阅没有提供流量和到期信息');
    });
  });

  test('延迟读成带语境的话：未测速、超时、多少毫秒', () {
    expect(spokenLatency(zh, delay: 0, tested: false), '未测速');
    expect(spokenLatency(zh, delay: 0, tested: true), '超时');
    expect(spokenLatency(zh, delay: 87, tested: true), '延迟 87 毫秒');
  });

  test('出口 IP 的读屏名称：显示、遮蔽、加载、失败、未知', () {
    expect(exitIpSpoken(zh, hidden: false, loading: false, failed: false, flag: '🇹🇭', ip: '203.0.113.7'), '出口 IP 🇹🇭 203.0.113.7');
    expect(exitIpSpoken(zh, hidden: true, loading: true, failed: false, flag: '🇹🇭', ip: '203.0.113.7'), '出口 IP 已隐藏');
    expect(exitIpSpoken(zh, hidden: false, loading: true, failed: false), '出口 IP，正在获取');
    expect(exitIpSpoken(zh, hidden: false, loading: false, failed: true), '出口 IP 未取到');
    expect(exitIpSpoken(zh, hidden: false, loading: false, failed: false), '出口 IP 未知');
  });

  testWidgets('节点块：名字里的「|」读成停顿，分组读出落到哪个节点，延迟带语境', (tester) async {
    await pump(
      tester,
      ProxyTile(name: '自动选择 | 香港', delay: 92, tested: true, radius: BorderRadius.zero, selected: true, via: '🇭🇰 香港 01', onTap: () {}),
    );
    expect(tester.getSemantics(find.byType(ProxyTile)).label, '自动选择，香港，当前使用 🇭🇰 香港 01，延迟 92 毫秒');
  });

  testWidgets('主页展开的代理组：每一项读出这个组当前用的节点和延迟', (tester) async {
    await pump(
      tester,
      HomeGroupPicker(
        open: true,
        options: const [
          GroupOption(tag: 'a', label: '节点选择 (3)', current: '🇭🇰 香港 01'),
          GroupOption(tag: 'b', label: 'DIRECT', delay: 92, tested: true),
        ],
        selected: 0,
        onSelect: (_) {},
      ),
    );
    expect(find.bySemanticsLabel('节点选择 (3)，当前使用 🇭🇰 香港 01，未测速'), findsOneWidget);
    expect(find.bySemanticsLabel('DIRECT，延迟 92 毫秒'), findsOneWidget);
  });

  testWidgets('自己加的规则展开后，三块去向带「去向」两个字', (tester) async {
    await pump(
      tester,
      SingleChildScrollView(
        child: UserRuleTile(
          entry: const AppendRuleEntry(id: 1, position: 0, target: 'direct', ruleType: 'domain_suffix', value: 'example.com'),
          radius: BorderRadius.zero,
          onTarget: (_) {},
          onDelete: () {},
        ),
      ),
    );
    await tester.tap(find.text('example.com'));
    await tester.pumpAndSettle();
    for (final t in ['去向 直连', '去向 阻断', '去向 代理']) {
      expect(find.bySemanticsLabel(t), findsOneWidget);
    }
  });

  group('电源键', () {
    Future<SemanticsNode> node(WidgetTester tester, ConnectionPhase phase, {bool enabled = true}) async {
      await pump(tester, Center(child: PowerButton(phase: phase, onTap: () {}, enabled: enabled)), settle: false);
      return tester.getSemantics(find.byKey(const ValueKey('power-button')));
    }

    testWidgets('断开中读「正在断开」，不是听起来像按钮名的「断开连接」', (tester) async {
      expect((await node(tester, ConnectionPhase.disconnecting)).label, '正在断开');
    });

    testWidgets('没有订阅时它叫「添加订阅」，是普通按钮，不报开关状态', (tester) async {
      final n = await node(tester, ConnectionPhase.idle, enabled: false);
      expect(n.label, '添加订阅');
      expect(n.getSemanticsData().flagsCollection.isToggled, Tristate.none);
    });

    testWidgets('有订阅时报开关状态', (tester) async {
      final n = await node(tester, ConnectionPhase.connected);
      expect(n.getSemanticsData().flagsCollection.isToggled, Tristate.isTrue);
    });
  });

  testWidgets('连接阶段变了，在任何一页都播报一次；没变不播报', (tester) async {
    final said = captureAnnouncements(tester);
    Widget at(ConnectionPhase p) => PhaseAnnouncer(phase: p, child: const SizedBox());
    await pump(tester, at(ConnectionPhase.idle));
    expect(said, isEmpty, reason: '刚打开不播报');
    await pump(tester, at(ConnectionPhase.connecting));
    await pump(tester, at(ConnectionPhase.connecting));
    await pump(tester, at(ConnectionPhase.connected));
    await pump(tester, at(ConnectionPhase.disconnecting));
    await pump(tester, at(ConnectionPhase.idle));
    await pump(tester, at(ConnectionPhase.failed));
    expect(said, ['连接中', '已连接', '正在断开', '未连接', '连接失败']);
  });

  testWidgets('连着时换成直连、再换回来：各播报一次', (tester) async {
    final said = captureAnnouncements(tester);
    Widget at(ConnectionPhase p, {required bool direct}) =>
        PhaseAnnouncer(phase: p, direct: direct, child: const SizedBox());
    await pump(tester, at(ConnectionPhase.connecting, direct: true));
    await pump(tester, at(ConnectionPhase.connected, direct: true));
    await pump(tester, at(ConnectionPhase.connected, direct: false));
    // 没连着时模式变了不播报
    await pump(tester, at(ConnectionPhase.idle, direct: false));
    await pump(tester, at(ConnectionPhase.idle, direct: true));
    expect(said, ['直连中', '已连接', '未连接']);
  });

  testWidgets('更新中的转圈读「正在更新订阅」，不是动作名「更新订阅」', (tester) async {
    await pump(tester, const Center(child: SyncNote(status: SyncStatus.loading)), settle: false);
    expect(find.bySemanticsLabel('正在更新订阅'), findsOneWidget);
  });

  testWidgets('可点的块能带「点按提示」：读屏读「点按两次即可……」', (tester) async {
    await pump(tester, Center(child: Pressable(semanticLabel: '出口 IP 已隐藏', tapHint: '显示出口 IP', onTap: () {}, child: const Text('x'))));
    expect(
      tester.getSemantics(find.byType(Pressable)),
      matchesSemantics(label: '出口 IP 已隐藏', isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true, onTapHint: '显示出口 IP'),
    );
  });

  testWidgets('底部面板的标题在读屏里是「标题」', (tester) async {
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showConfirmSheet(context, title: '确认删除', message: '说明', confirmLabel: '删除'),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.text('确认删除')), matchesSemantics(label: '确认删除', isHeader: true));
  });
}

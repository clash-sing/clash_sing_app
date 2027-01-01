import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_page_tv_shell_rig.dart';

/// 电视节点页的测速结论：只属于「这一次连接 + 这个订阅」；整组测速过了估算时间没有结果写「超时」。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    latencyVerdicts.useScope(Object());
  });

  final groups = [
    tvGroup('group-a', ['a0', 'a1']),
    // 和第一组有一个同名的节点：算节点数时只算一次
    tvGroup('group-b', ['a1', for (var i = 0; i < 10; i++) 'b$i']),
  ];

  bool timeoutOn(String key) => find
      .descendant(of: find.byKey(ValueKey(key)), matching: find.textContaining('Timeout', findRichText: true))
      .evaluate()
      .isNotEmpty;

  testWidgets('断开再连上、换订阅：不带着上一次的「超时」', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups);
    latencyVerdicts.markNodeFailed('a1');
    await rig.settle();
    expect(timeoutOn('tv-proxy-card-a1'), isTrue, reason: '前提：测不通的节点写「超时」');

    await rig.disconnect();
    await rig.connect();
    expect(timeoutOn('tv-proxy-card-a1'), isFalse, reason: '重新连上以后不该还写「超时」');

    latencyVerdicts.markNodeFailed('a1');
    await rig.settle();
    expect(timeoutOn('tv-proxy-card-a1'), isTrue);
    // ignore: invalid_use_of_visible_for_testing_member
    rig.profile.emit(rig.profile.state.copyWith(profileId: 2));
    await rig.settle();
    expect(timeoutOn('tv-proxy-card-a1'), isFalse, reason: '换订阅以后不该还写「超时」');
    latencyVerdicts.useScope(Object());
  });

  testWidgets('按测速：撤下这一组上一次的估算；退回整组测速时按所有分组的节点数登记，过了估算时间写「超时」', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups);
    latencyVerdicts.markTested('group-a', now: DateTime.now().subtract(const Duration(minutes: 1)));
    await rig.settle();
    expect(timeoutOn('tv-proxy-card-a0'), isTrue, reason: '前提：上一次整组测速没有结果');

    await rig.press(LogicalKeyboardKey.arrowUp);
    await rig.press(LogicalKeyboardKey.select);
    expect(rig.proxies.tested.single.groupTag, 'group-a');
    expect(timeoutOn('tv-proxy-card-a0'), isFalse, reason: '重新测速时撤下上一次的「超时」');

    final fallback = rig.proxies.tested.single.onFallback;
    expect(fallback, isNotNull, reason: '退回整组测速时要登记估算');
    fallback!();
    // 12 个不同名字的节点排成两批：31 秒以后才下结论
    final now = DateTime.now();
    bool timedOutAt(Duration after) => latencyVerdicts.timedOut('group-a', urlTestTime: 0, now: now.add(after));
    expect(timedOutAt(const Duration(seconds: 29)), isFalse);
    expect(timedOutAt(const Duration(seconds: 32)), isTrue);
    expect(timeoutOn('tv-proxy-card-a0'), isFalse);
    latencyVerdicts.useScope(Object());
    // 等测速图标摆完
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('整组测速没有结果、过了估算时间：节点写「超时」', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: groups);
    latencyVerdicts.markTested('group-a', now: DateTime.now().subtract(const Duration(seconds: 40)), nodeCount: 12);
    await rig.settle();
    expect(timeoutOn('tv-proxy-card-a0'), isTrue);
    expect(timeoutOn('tv-proxy-card-a1'), isTrue);
    latencyVerdicts.useScope(Object());
  });

  testWidgets('分组自己没有测速记录：写它落到的那个节点的延迟；那个节点测不通时写「超时」', (tester) async {
    final rig = await TvProxiesRig.pump(tester, groups: [
      tvGroup('group-a', ['group-b', 'a0']),
      tvGroup('group-b', ['b0', 'b1'], delays: {'b0': 77}),
    ]);
    bool shows(String text) => find
        .descendant(
          of: find.byKey(const ValueKey('tv-proxy-card-group-b')),
          matching: find.textContaining(text, findRichText: true),
        )
        .evaluate()
        .isNotEmpty;
    expect(shows('77'), isTrue);
    latencyVerdicts.markNodeFailed('b0', recordTime: 1000);
    await rig.settle();
    expect(shows('Timeout'), isTrue);
    latencyVerdicts.useScope(Object());
  });
}

import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页：当前节点测速超时，「已连接」后面写出来。
void main() {
  setUp(SettingsStorage.mockInit);

  const hint = ValueKey('home-node-timeout');
  const list = ValueKey('home-nodes');

  Future<DesktopHomeRig> open(
    WidgetTester tester, {
    Size size = const Size(1000, 700),
    bool selectable = true,
    bool nested = false,
    List<String> nodes = const ['node-a', 'node-b', 'node-c'],
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(selectable: selectable, nested: nested, nodes: nodes);
    addTearDown(rig.dispose);
    rig.vpn.push(connectedState().copyWith(groups: rig.group.state.groups));
    await tester.pump();
    await tester.pumpWidget(rig.page());
    await tester.pumpAndSettle();
    return rig;
  }

  testWidgets('当前节点测速超时：「已连接」后面写出来，下面的列表不动；重新测速后撤掉', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester);
      expect(find.text('node-a'), findsOneWidget, reason: '前提：当前节点是 node-a');
      expect(find.byKey(hint), findsNothing);
      final top = tester.getTopLeft(find.byKey(list)).dy;

      latencyVerdicts.markNodeFailed('node-a');
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(hint)).data, '测速超时，在下面换节点');
      expect(tester.getTopLeft(find.byKey(list)).dy, top, reason: '提示出现时节点列表移动了');
      expect(find.bySemanticsLabel(RegExp('node-a.*测速超时')), findsOneWidget);

      // 单独等一次重画：后面标记别的节点时也会通知重画，不能靠它撤下提示
      latencyVerdicts.clearNodes(['node-a']);
      await tester.pumpAndSettle();
      expect(find.byKey(hint), findsNothing, reason: '重新测速后提示没有马上撤下');

      latencyVerdicts.markNodeFailed('node-b');
      await tester.pumpAndSettle();
      expect(find.byKey(hint), findsNothing, reason: '超时的不是当前节点');
    } finally {
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('退回整组测速、「超时」是按时间估的：不写提示', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester);
      // 没有逐个节点的结论：节点可能还在排队，或者没有测到。下面的列表测的是默认代理组
      latencyVerdicts.markTested('proxy', now: DateTime.now().subtract(const Duration(minutes: 1)));
      await tester.pumpAndSettle();
      expect(latencyVerdicts.timedOut('proxy', urlTestTime: 0), isTrue, reason: '前提：估算认为超时');
      expect(find.byKey(hint), findsNothing, reason: '节点不一定不通，却写了提示');
    } finally {
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('默认代理组是自动选择、下面的列表不能手动选：只写「超时」，不写换节点', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, selectable: false);
      latencyVerdicts.markNodeFailed('node-a');
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(hint)).data, '超时');
      expect(find.bySemanticsLabel(RegExp('node-a.*超时')), findsOneWidget);
    } finally {
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final (selectable, text) in [(true, '测速超时，在下面换节点'), (false, '超时')]) {
    testWidgets('当前节点在里面一层的组里：按下面列的默认代理组${selectable ? '能' : '不能'}手动选来写', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final rig = await open(tester, selectable: selectable, nested: true);
        expect(rig.proxies.state.selectedGroupItem?.tag, 'node-a', reason: '前提：当前节点是 node-a');
        latencyVerdicts.markNodeFailed('node-a');
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(find.byKey(hint)).data, text);
      } finally {
        latencyVerdicts.useScope(Object());
        await tester.pumpAndSettle();
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('下面的列表里没有别的节点：只写「超时」，不写换节点', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, nodes: ['node-a']);
      latencyVerdicts.markNodeFailed('node-a');
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(hint)).data, '超时');
    } finally {
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('窄窗口：节点名和提示都在，不溢出', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, size: const Size(480, 700));
      latencyVerdicts.markNodeFailed('node-a');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('node-a'), findsOneWidget);
      expect(find.byKey(hint), findsOneWidget);
    } finally {
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  group('提示出现前后节点名和节点列表都不移动，不溢出', () {
    const nodeName = ValueKey('home-node-name');

    for (final (name, width, textScale) in [
      ('node-a', 1000.0, 1.0),
      ('node-a', 520.0, 1.0),
      ('node-a', 480.0, 1.6),
      ('示例节点' * 3, 600.0, 1.0),
      ('示例节点' * 7, 600.0, 1.0),
      ('示例节点' * 7, 520.0, 1.6),
    ]) {
      testWidgets('节点名 ${name.length} 个字，宽 $width，字号 $textScale 倍', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        try {
          final rig = await open(tester, size: Size(width, 700));
          // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
          rig.proxies.emit(
            rig.proxies.state.copyWith(
              selectedGroupItem: ClientGroupItem(tag: name, type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(hint), findsNothing, reason: '前提：还没有超时');
          final before = tester.getRect(find.byKey(nodeName));
          final top = tester.getTopLeft(find.byKey(list)).dy;

          latencyVerdicts.markNodeFailed(name);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '提示出现后溢出了');
          expect(tester.getRect(find.byKey(nodeName)), before, reason: '提示出现后节点名动了');
          expect(tester.getTopLeft(find.byKey(list)).dy, top, reason: '提示出现后节点列表移动了');
          // 提示在「已连接」那一行里，跟在它后面
          final state = tester.getRect(find.byKey(const ValueKey('home-state')));
          final note = tester.getRect(find.byKey(hint));
          expect(note.left, greaterThan(state.right));
          expect(note.center.dy, closeTo(state.center.dy, 2));
        } finally {
          latencyVerdicts.useScope(Object());
          await tester.pumpAndSettle();
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  });
}

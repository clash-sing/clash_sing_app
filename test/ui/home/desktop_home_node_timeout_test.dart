import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页：当前节点测速超时，节点名右边写出来。
void main() {
  setUp(SettingsStorage.mockInit);

  const hint = ValueKey('home-node-timeout');
  const list = ValueKey('home-nodes');

  Future<DesktopHomeRig> open(WidgetTester tester, {Size size = const Size(1000, 700), bool selectable = true}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(selectable: selectable);
    addTearDown(rig.dispose);
    rig.vpn.push(connectedState());
    await tester.pump();
    await tester.pumpWidget(rig.page());
    await tester.pumpAndSettle();
    return rig;
  }

  testWidgets('当前节点测速超时：节点名右边写出来，下面的列表不动；重新测速后撤掉', (tester) async {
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

      latencyVerdicts.clearNodes(['node-a']);
      latencyVerdicts.markNodeFailed('node-b');
      await tester.pumpAndSettle();
      expect(find.byKey(hint), findsNothing, reason: '超时的不是当前节点');
    } finally {
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('退回整组测速、估算时间过了仍没有结果：同样写出来', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester);
      // 主页下面的节点列表测的是默认代理组
      latencyVerdicts.markTested('proxy', now: DateTime.now().subtract(const Duration(minutes: 1)));
      await tester.pumpAndSettle();
      expect(find.byKey(hint), findsOneWidget);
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
}

import 'dart:async';

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_page_rig.dart';

/// 节点页上「还没有连接」的那一条说明和它的「连接」键：连接请求已经被接受、前置检查还在走的
/// 这一段不显示（这时再点「连接」没有反应）。
void main() {
  setUp(SettingsStorage.mockInit);

  tearDown(() {
    connectClock = DateTime.now;
    freshGate = ensureSubscriptionFresh;
  });

  const note = ValueKey('proxies-not-connected');

  testWidgets('点了「连接」、前置检查还在走：说明条撤掉；取消以后回来；检查走完不发启动请求', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var now = DateTime(2000);
    connectClock = () => now;
    final gate = Completer<void>();
    freshGate = () => gate.future;
    final rig = ProxiesPageRig();
    addTearDown(rig.dispose);
    try {
      await rig.pump(tester, connected: false);
      expect(find.byKey(note), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('proxies-connect')));
      await tester.pump();
      expect(connectPreparing.value, isTrue);
      expect(find.byKey(note), findsNothing, reason: '连接请求已被接受、前置检查还在走：不再显示「还没有连接」和「连接」键');
      now = now.add(const Duration(seconds: 1));
      requestCancelConnect(tester.element(find.byType(Scaffold).first));
      await tester.pump();
      expect(find.byKey(note), findsOneWidget);
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('触控的平台（平板走同一个框架）：没有那一条说明，准备中的标记也不改变这一页', (tester) async {
    final rig = ProxiesPageRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, connected: false);
    expect(find.byKey(note), findsNothing);
    connectPreparing.value = true;
    addTearDown(() => connectPreparing.value = false);
    await tester.pump();
    expect(find.byKey(note), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

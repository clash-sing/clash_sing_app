import 'dart:async';

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/ui/main/destop/connect_switch.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../main/shell_rig.dart';
import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页：上一次没连上，点「重试」以后前置检查还在走的那一段，
/// 标题、失败原因、转圈、按钮上的字说的是同一件事（正在连接）。
void main() {
  setUp(SettingsStorage.mockInit);

  tearDown(() {
    connectClock = DateTime.now;
    freshGate = ensureSubscriptionFresh;
  });

  const button = ValueKey('home-idle-connect');
  const reason = ValueKey('home-idle-reason');
  const progress = ValueKey('home-idle-progress');
  const failed = VpnState(failure: VpnErrorKind.ruleSetDownload);

  Future<DesktopHomeRig> open(WidgetTester tester, {VpnState state = failed}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(700, 700);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig();
    addTearDown(rig.dispose);
    rig.vpn.push(state);
    await tester.pump();
    await tester.pumpWidget(rig.page());
    await tester.pumpAndSettle();
    return rig;
  }

  String buttonText(WidgetTester tester) =>
      tester.widget<Text>(find.descendant(of: find.byKey(button), matching: find.byType(Text))).data!;

  testWidgets('失败以后点「重试」、前置检查还在走：标题写「连接中」，失败原因撤掉，有转圈，按钮写「取消」；再失败时失败的样子回来', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final gate = Completer<void>();
    freshGate = () => gate.future;
    try {
      final rig = await open(tester);
      // 没有在准备中：失败的标题和原因照常显示
      expect(find.text('连接失败'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(reason)).data, '首次连接要下载分流规则，没有下载下来：检查网络后重试。');
      expect(buttonText(tester), '重试');
      expect(find.byKey(progress), findsNothing);

      await tester.tap(find.byKey(button));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(connectPreparing.value, isTrue);
      expect(find.text('连接失败'), findsNothing, reason: '重试的前置检查还在走：标题不应还写「连接失败」');
      expect(find.text('连接中'), findsOneWidget);
      expect(find.byKey(reason), findsNothing, reason: '重试的前置检查还在走：上一次的失败原因不应还在');
      expect(find.byKey(progress), findsOneWidget);
      expect(buttonText(tester), '取消');

      // 检查走完、请求发出去，内核又报了失败
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(rig.vpn.events.whereType<VpnStartRequested>(), hasLength(1));
      rig.vpn.push(const VpnState(failure: VpnErrorKind.permissionDenied, error: 'denied', errorIsFailure: true));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(connectPreparing.value, isFalse);
      expect(find.text('连接失败'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(reason)).data, isNot('首次连接要下载分流规则，没有下载下来：检查网络后重试。'));
      expect(buttonText(tester), '重试');
      expect(find.byKey(progress), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('没有失败过、点「连接」、前置检查还在走：同样写「连接中」、有转圈、按钮写「取消」', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var now = DateTime(2000);
    connectClock = () => now;
    final gate = Completer<void>();
    freshGate = () => gate.future;
    try {
      await open(tester, state: const VpnState());
      expect(find.text('未连接'), findsOneWidget);
      expect(buttonText(tester), '连接');
      await tester.tap(find.byKey(button));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('连接中'), findsOneWidget);
      expect(find.byKey(reason), findsNothing);
      expect(find.byKey(progress), findsOneWidget);
      expect(buttonText(tester), '取消');
      now = now.add(const Duration(seconds: 1));
      await tester.tap(find.byKey(button));
      await tester.pump();
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('未连接'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('失败以后点「重试」又取消：回到失败的样子', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var now = DateTime(2000);
    connectClock = () => now;
    final gate = Completer<void>();
    freshGate = () => gate.future;
    try {
      final rig = await open(tester);
      await tester.tap(find.byKey(button));
      await tester.pump();
      now = now.add(const Duration(seconds: 1));
      await tester.tap(find.byKey(button));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('连接失败'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(reason)).data, '首次连接要下载分流规则，没有下载下来：检查网络后重试。');
      expect(buttonText(tester), '重试');
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('宽窗口的侧栏：失败以后再连、前置检查还在走的那一段，侧栏不再写失败原因和「看日志」', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var now = DateTime(2000);
    connectClock = () => now;
    final gate = Completer<void>();
    freshGate = () => gate.future;
    final rig = ShellRig();
    addTearDown(rig.dispose);
    try {
      await rig.pump(tester, width: 900);
      // 不在主页上（主页中间自己写原因、放「看日志」）：侧栏写原因
      await tester.tap(find.text('节点'));
      rig.vpn.push(failed);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('desktop-status-logs')), findsOneWidget);
      await tester.tap(find.byType(ConnectSwitch));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(connectPreparing.value, isTrue);
      expect(find.byKey(const ValueKey('desktop-status-logs')), findsNothing);
      expect(find.byKey(const ValueKey('desktop-status-failure')), findsNothing);
      now = now.add(const Duration(seconds: 1));
      await tester.tap(find.byType(ConnectSwitch));
      await tester.pump();
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(find.byKey(const ValueKey('desktop-status-logs')), findsOneWidget);
      expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

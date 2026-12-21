import 'dart:async';
import 'dart:io' as io;

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/ui/main/destop/connect_switch.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/floating_bar.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_rig.dart';

/// 鼠标操作的平台上把窗口拖窄（不到 720）以后侧栏只剩图标：连接请求已经被接受、
/// 前置检查还在走的这一段，连接开关和切换电源的快捷键跟宽窗口一样算「连接中」。
void main() {
  setUp(SettingsStorage.mockInit);

  tearDown(() {
    connectClock = DateTime.now;
    freshGate = ensureSubscriptionFresh;
  });

  /// 切换电源的快捷键：主修饰键加回车（主修饰键跟着运行测试的机器）。
  Future<void> togglePower(WidgetTester tester) async {
    final primary = io.Platform.isMacOS ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(primary);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(primary);
    await tester.pump();
  }

  ConnectionPhase barPhase(WidgetTester tester) => tester.widget<FloatingBar>(find.byType(FloatingBar)).phase;

  ConnectionPhase switchPhase(WidgetTester tester) =>
      tester.widget<ConnectSwitch>(find.byType(ConnectSwitch)).phase;

  testWidgets('窄窗口、前置检查还在走：连接开关算连接中；按切换电源的快捷键是取消，检查走完不发启动请求', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var now = DateTime(2000);
    connectClock = () => now;
    final gate = Completer<void>();
    freshGate = () => gate.future;
    final rig = ShellRig();
    addTearDown(rig.dispose);
    try {
      await rig.pump(tester, width: 600);
      expect(switchPhase(tester), ConnectionPhase.idle);
      await tester.tap(find.byType(ConnectSwitch));
      await tester.pump();
      expect(connectPreparing.value, isTrue);
      expect(switchPhase(tester), ConnectionPhase.connecting, reason: '请求已被接受、前置检查还在走：连接开关应算连接中');
      now = now.add(const Duration(seconds: 1));
      await togglePower(tester);
      expect(connectPreparing.value, isFalse, reason: '连接中按切换电源的快捷键应取消这一次连接');
      expect(switchPhase(tester), ConnectionPhase.idle);
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('窄窗口、内核已经在启动：按切换电源的快捷键发出停止请求（和宽窗口一样能取消）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final rig = ShellRig();
    addTearDown(rig.dispose);
    try {
      await rig.pump(tester, width: 600);
      rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
      await tester.pump();
      await tester.pump();
      expect(switchPhase(tester), ConnectionPhase.connecting);
      await togglePower(tester);
      expect(rig.vpn.events.whereType<VpnStopRequested>(), hasLength(1), reason: '内核启动中按切换电源的快捷键应发出停止请求');
      expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
      // 正在断开时这个快捷键没有反应
      rig.vpn.events.clear();
      rig.vpn.push(const VpnState(proxyState: ProxyStopping()));
      await tester.pump();
      await tester.pump();
      await togglePower(tester);
      expect(rig.vpn.events, isEmpty);
      rig.vpn.push(const VpnState());
      await tester.pump(const Duration(seconds: 5));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('触控的平台：底部栏只跟内核的状态，不看准备中的标记', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final rig = ShellRig();
    addTearDown(rig.dispose);
    try {
      await rig.pump(tester, width: 600);
      connectPreparing.value = true;
      addTearDown(() => connectPreparing.value = false);
      await tester.pump();
      expect(barPhase(tester), ConnectionPhase.idle);
      rig.vpn.push(const VpnState(failure: VpnErrorKind.other));
      await tester.pump();
      await tester.pump();
      expect(barPhase(tester), ConnectionPhase.failed);
      connectPreparing.value = false;
      rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
      await tester.pump();
      await tester.pump();
      expect(barPhase(tester), ConnectionPhase.connecting);
      rig.vpn.push(const VpnState());
      await tester.pump(const Duration(seconds: 5));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

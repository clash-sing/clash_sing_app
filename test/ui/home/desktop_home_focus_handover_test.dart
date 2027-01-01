import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 桌面的主页连上、断开时换一种版式：用键盘按的「连接」「断开」，换完以后焦点在新版式里对应的那一颗上。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    freshGate = () async {};
  });
  tearDown(() {
    connectClock = DateTime.now;
    freshGate = ensureSubscriptionFresh;
  });
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});

  const connect = ValueKey('home-idle-connect');
  const disconnect = ValueKey('home-disconnect');

  /// 键盘焦点在不在 [key] 里面。
  bool focused(Key key) {
    var inside = false;
    FocusManager.instance.primaryFocus?.context?.visitAncestorElements((e) {
      inside = e.widget.key == key;
      return !inside;
    });
    return inside;
  }

  Future<DesktopHomeRig> open(WidgetTester tester, VpnState state, {bool still = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig();
    addTearDown(rig.dispose);
    rig.vpn.push(state);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view).copyWith(disableAnimations: still),
        child: rig.page(),
      ),
    );
    await tester.pumpAndSettle();
    return rig;
  }

  Future<void> tabTo(WidgetTester tester, Key key) async {
    for (var i = 0; i < 20 && !focused(key); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focused(key), isTrue);
  }

  /// 状态换成 [state]，等版式换完（连接中有一直转的圈，不能等它停）。
  Future<void> to(WidgetTester tester, DesktopHomeRig rig, VpnState state) async {
    rig.vpn.push(state);
    await tester.pump();
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  for (final still in [false, true]) {
    final note = still ? '（系统关了动画）' : '';

    testWidgets('按回车连接$note：连上以后焦点在「断开」上', (tester) async {
      final rig = await open(tester, const VpnState(), still: still);
      await tabTo(tester, connect);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await to(tester, rig, const VpnState(proxyState: ProxyStarting()));
      expect(focused(connect), isTrue, reason: '连接中同一颗键变成「取消」');
      await to(tester, rig, connectedState());
      expect(focused(disconnect), isTrue);
      await tester.pump(const Duration(seconds: 4));
    }, variant: desktop);

    testWidgets('按回车断开$note：断开以后焦点在「连接」上', (tester) async {
      final rig = await open(tester, connectedState(), still: still);
      await tabTo(tester, disconnect);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await to(tester, rig, const VpnState(proxyState: ProxyStopping()));
      await to(tester, rig, const VpnState());
      expect(focused(connect), isTrue);
    }, variant: desktop);
  }

  testWidgets('用鼠标点的连接：连上以后「断开」上不冒出焦点', (tester) async {
    final rig = await open(tester, const VpnState());
    await tester.tap(find.byKey(connect), kind: PointerDeviceKind.mouse);
    await to(tester, rig, const VpnState(proxyState: ProxyStarting()));
    await to(tester, rig, connectedState());
    expect(focused(disconnect), isFalse);
    await tester.pump(const Duration(seconds: 4));
  }, variant: desktop);

  testWidgets('等断开的时候人把焦点移到了别处：不抢回来', (tester) async {
    final rig = await open(tester, connectedState());
    await tabTo(tester, disconnect);
    await to(tester, rig, const VpnState(proxyState: ProxyStopping()));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final elsewhere = FocusManager.instance.primaryFocus;
    expect(elsewhere, isNot(isA<FocusScopeNode>()));
    await to(tester, rig, const VpnState());
    expect(FocusManager.instance.primaryFocus, elsewhere);
  }, variant: desktop);

  testWidgets('版式还没换完又换回去：焦点仍在「断开」上，不报错', (tester) async {
    final rig = await open(tester, connectedState());
    await tabTo(tester, disconnect);
    rig.vpn.push(const VpnState(proxyState: ProxyStopping()));
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await to(tester, rig, connectedState());
    expect(focused(disconnect), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 4));
  }, variant: desktop);
}

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页、没有选中的订阅（最后一个订阅被删掉了）：内核不在停止状态时，
/// 主页照内核的阶段显示，不拿「还没有订阅」盖住。
void main() {
  setUp(SettingsStorage.mockInit);

  const empty = ValueKey('home-empty');
  const idle = ValueKey('home-idle');
  const button = ValueKey('home-idle-connect');

  Future<DesktopHomeRig> open(WidgetTester tester, VpnState state) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(700, 700);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(profileId: 0);
    addTearDown(rig.dispose);
    rig.vpn.push(state);
    await tester.pump();
    await tester.pumpWidget(rig.page());
    // 连接中有一个一直转的圈：不等到全部静止
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    return rig;
  }

  testWidgets('内核在启动：写「连接中」，有「取消」，点了发出停止请求；没有「还没有订阅」', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final rig = await open(tester, const VpnState(proxyState: ProxyStarting()));
      expect(find.byKey(empty), findsNothing, reason: '内核在启动时不应显示「还没有订阅」的空状态');
      expect(find.text('还没有订阅'), findsNothing);
      expect(find.byKey(idle), findsOneWidget);
      expect(find.text('连接中'), findsOneWidget);
      expect(find.descendant(of: find.byKey(button), matching: find.text('取消')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(button));
      await tester.pump();
      expect(rig.vpn.events.whereType<VpnStopRequested>(), hasLength(1));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('内核在停止：写「正在断开」，没有「还没有订阅」', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, const VpnState(proxyState: ProxyStopping()));
      expect(find.byKey(empty), findsNothing, reason: '内核在停止时不应显示「还没有订阅」的空状态');
      expect(find.byKey(idle), findsOneWidget);
      expect(find.text('正在断开'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('内核停着：还是「还没有订阅」和「添加订阅」', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, const VpnState());
      expect(find.byKey(empty), findsOneWidget);
      expect(find.text('还没有订阅'), findsOneWidget);
      expect(find.byKey(const ValueKey('home-empty-add')), findsOneWidget);
      expect(find.byKey(idle), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('内核停着、上一次没连上：也是「还没有订阅」（没有订阅就没有可重试的连接）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, const VpnState(failure: VpnErrorKind.other));
      expect(find.byKey(empty), findsOneWidget);
      expect(find.text('连接失败'), findsNothing);
      expect(find.byKey(idle), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('连着：已连接的版式，看得见「已连接」和「断开」', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, connectedState());
      expect(find.byKey(empty), findsNothing);
      expect(tester.widget<Text>(find.byKey(const ValueKey('home-state'))).data, '已连接');
      expect(find.byKey(const ValueKey('home-disconnect')), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('启动中订阅没了、随后停下：回到「还没有订阅」', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final rig = await open(tester, const VpnState(proxyState: ProxyStarting()));
      rig.vpn.push(const VpnState());
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byKey(empty), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('没有订阅、默认大小的窗口：说明写成一行，最后一个字不单独折到下一行', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(624, 668);
      addTearDown(tester.view.reset);
      final rig = DesktopHomeRig(profileId: 0);
      addTearDown(rig.dispose);
      await tester.pumpWidget(rig.page(textScale: 1.1));
      await tester.pumpAndSettle();
      final hint = find.text('添加一个订阅以后就能连接。订阅链接由你的服务商提供。');
      expect(tester.getSize(hint).height, lessThan(13 * 1.1 * 1.5 * 1.5));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

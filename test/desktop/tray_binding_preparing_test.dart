import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/tray_binding.dart';
import 'package:clash_sing_app/src/desktop/tray_menu_model.dart';
import 'package:clash_sing_app/src/desktop/tray_service.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/recording_vpn_bloc.dart';

class _NoSubscriptions extends SubscriptionItemCubit {
  @override
  Future<void> ensureLoaded(int profileId) async {}
}

/// 托盘菜单：连接请求已经被接受、前置检查还在走的这一段（内核还停着）也写「取消连接」，
/// 点了是取消这一次连接。
void main() {
  late RecordingVpnBloc vpn;
  late ProfileCubit profile;
  late GroupCubit groups;

  /// 最近一次交给托盘的菜单，和点「连接 / 断开」那一项时调的回调。
  TrayMenuModel? model;
  Future<void> Function(TrayPowerAction action)? power;

  setUp(() {
    vpn = RecordingVpnBloc();
    profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    groups = GroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: _NoSubscriptions());
    model = null;
    power = null;
    traySync =
        (
          TrayMenuModel m, {
          required Future<void> Function(TrayPowerAction action) onPower,
          required Future<void> Function(String mode) onMode,
          required Future<void> Function() onNode,
        }) {
          model = m;
          power = onPower;
        };
  });

  tearDown(() async {
    traySync = TrayService.instance.sync;
    connectClock = DateTime.now;
    freshGate = ensureSubscriptionFresh;
    await groups.close();
    await profile.close();
    await vpn.close();
  });

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<VpnBloc>.value(value: vpn),
        BlocProvider<ProfileCubit>.value(value: profile),
        BlocProvider<GroupCubit>.value(value: groups),
      ],
      child: MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: const TrayBinding(child: SizedBox()),
      ),
    ),
  );

  /// 内核的状态变了：等它传到界面。
  Future<void> push(WidgetTester tester, VpnState state) async {
    vpn.push(state);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('从托盘点「连接」、前置检查还在走：菜单换成「取消连接」；点它是取消，检查走完不发启动请求', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var now = DateTime(2000);
    connectClock = () => now;
    final gate = Completer<void>();
    freshGate = () => gate.future;
    try {
      await pump(tester);
      await tester.pump();
      expect(model!.powerLabel, '连接');
      expect(model!.powerAction, TrayPowerAction.connect);
      unawaited(power!(TrayPowerAction.connect));
      await tester.pump();
      expect(connectPreparing.value, isTrue);
      expect(model!.powerLabel, '取消连接');
      expect(model!.powerEnabled, isTrue);
      expect(model!.powerAction, TrayPowerAction.disconnect);
      expect(model!.tooltip, contains('连接中'));
      now = now.add(const Duration(seconds: 1));
      await power!(model!.powerAction);
      await tester.pump();
      expect(connectPreparing.value, isFalse);
      expect(model!.powerLabel, '连接');
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(vpn.events.whereType<VpnStartRequested>(), isEmpty);
      // 启动请求没有发出去：内核没有东西可停
      expect(vpn.events.whereType<VpnStopRequested>(), isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('内核已经在启动：点「取消连接」发出停止请求；连着时点「断开」也是停止请求', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(tester);
      await push(tester, const VpnState(proxyState: ProxyStarting()));
      expect(model!.powerLabel, '取消连接');
      await power!(model!.powerAction);
      expect(vpn.events.whereType<VpnStopRequested>(), hasLength(1));
      vpn.events.clear();
      await push(tester, const VpnState(proxyState: ProxyStarted()));
      expect(model!.powerLabel, '断开');
      await power!(model!.powerAction);
      expect(vpn.events.whereType<VpnStopRequested>(), hasLength(1));
      expect(vpn.events.whereType<VpnStartRequested>(), isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('macOS 窗口收起时界面不重建：菜单照样跟着连接状态和准备中的标记变', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      await pump(tester);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(tester.binding.framesEnabled, isFalse);

      // 下面都不调 pump：窗口隐藏时没有帧
      connectPreparing.value = true;
      await tester.idle();
      expect(model!.powerLabel, '取消连接');
      connectPreparing.value = false;
      vpn.push(const VpnState(proxyState: ProxyStarted()));
      await tester.idle();
      expect(model!.powerLabel, '断开');
      vpn.push(const VpnState());
      await tester.idle();
      expect(model!.powerLabel, '连接');
    } finally {
      connectPreparing.value = false;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('触控的平台：菜单只跟内核的状态，不看准备中的标记，也不多一层监听', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await pump(tester);
      await tester.pump();
      connectPreparing.value = true;
      addTearDown(() => connectPreparing.value = false);
      await tester.pump();
      expect(model!.powerLabel, '连接');
      expect(model!.powerAction, TrayPowerAction.connect);
      expect(
        find.descendant(of: find.byType(TrayBinding), matching: find.byType(ValueListenableBuilder<bool>)),
        findsNothing,
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

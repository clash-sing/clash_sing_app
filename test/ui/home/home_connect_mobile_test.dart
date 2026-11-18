import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_connect_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/home_page.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_proxies.dart';
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 手机端首页连接卡测试：
/// 1. 未连接时整张卡都能点（不只是电源方块）；
/// 2. 连接中 / 断开中显示进度；
/// 3. 已连接时只有电源方块能断开，点卡片其它位置不断开（防误触断网）；
/// 4. IP 获取失败的提示走 l10n；
/// 5. 连接卡排在节点区之前：连接前后按钮在同一个位置。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });

  /// 手机尺寸渲染整个首页（非 TV、宽度低于桌面断点 → mobile 形态）。
  /// 返回插件调用记录，用来断言有没有发起连接 / 断开。
  Future<List<String>> pumpHome(
    WidgetTester tester, {
    required ProxyState proxyState,
    Future<IpModel?> Function()? ipLoader,
    Duration ipTimeout = const Duration(seconds: 15),
  }) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final calls = <String>[];
    final singBox = _RecordingSingBox(calls);
    final bloc = _StatefulFakeVpnBloc(VpnState(proxyState: proxyState), singBox: singBox);
    bloc.add(const VpnInitRequested());
    addTearDown(bloc.close);
    final profileCubit = ProfileCubit(vpnBloc: bloc, initialProfileId: 1);
    addTearDown(profileCubit.close);
    final subscriptionItemCubit = SubscriptionItemCubit();
    addTearDown(subscriptionItemCubit.close);
    final groupCubit = GroupCubit(
      vpnBloc: bloc,
      profileCubit: profileCubit,
      subscriptionItemCubit: subscriptionItemCubit,
    );
    addTearDown(groupCubit.close);
    final homeProxiesCubit = HomeProxiesCubit(
      vpnBloc: bloc,
      profileCubit: profileCubit,
      subscriptionItemCubit: subscriptionItemCubit,
      groupCubit: groupCubit,
    );
    addTearDown(homeProxiesCubit.close);
    final homeConnectCubit = HomeConnectCubit(
      loader: ipLoader ?? () async => null,
      timeout: ipTimeout,
    );
    addTearDown(homeConnectCubit.close);
    final windowsServiceCubit = WindowsServiceCubit(singBox: singBox);
    addTearDown(windowsServiceCubit.close);

    final originalChecker = notificationPermissionChecker;
    notificationPermissionChecker = (context) async {
      calls.add('check');
      return true;
    };
    addTearDown(() => notificationPermissionChecker = originalChecker);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: bloc),
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<SubscriptionItemCubit>.value(value: subscriptionItemCubit),
          BlocProvider<GroupCubit>.value(value: groupCubit),
          BlocProvider<HomeProxiesCubit>.value(value: homeProxiesCubit),
          BlocProvider<HomeConnectCubit>.value(value: homeConnectCubit),
          BlocProvider<WindowsServiceCubit>.value(value: windowsServiceCubit),
        ],
        child: MaterialApp(
          home: const HomePage(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    // 连接中状态有持续转动的进度指示器，pumpAndSettle 不会落定，改为固定推进
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    return calls;
  }

  testWidgets('未连接：点「点击连接」文字也发起连接，不必点中电源方块', (tester) async {
    final calls = await pumpHome(tester, proxyState: const ProxyStopped());

    await tester.tap(find.text('Tap to Connect'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    expect(calls, ['check', 'startVpn']);
  });

  testWidgets('连接中：连接卡里显示进度指示器', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarting());

    expect(find.text('Connecting'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(HomeConnect),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
  });

  testWidgets('已连接：点电源方块断开', (tester) async {
    final calls = await pumpHome(tester, proxyState: const ProxyStarted());

    await tester.tap(
      find.descendant(
        of: find.byType(HomeConnect),
        matching: find.byIcon(Icons.power_settings_new),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(calls, ['stopVpn']);
  });

  testWidgets('已连接：点「已连接」文字不断开（防误触断网）', (tester) async {
    final calls = await pumpHome(tester, proxyState: const ProxyStarted());

    await tester.tap(find.text('Connected'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 50));

    expect(calls, isEmpty);
  });

  testWidgets('IP 获取失败的提示按界面语言显示', (tester) async {
    await pumpHome(
      tester,
      proxyState: const ProxyStopped(),
      ipLoader: () async => throw Exception('network down'),
    );

    expect(find.text('Failed to get IP address'), findsOneWidget);
    expect(find.text('IP 地址获取失败'), findsNothing);
  });

  testWidgets('IP 加载中也能手动刷新重试', (tester) async {
    final never = Completer<IpModel?>();
    await pumpHome(
      tester,
      proxyState: const ProxyStopped(),
      ipLoader: () => never.future,
      ipTimeout: const Duration(seconds: 5),
    );

    expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
    // find.byTooltip 在组件拆包后匹配不到 material_ui 的 Tooltip，
    // 这里直接断言刷新图标本身（首页唯一）
    expect(find.byIcon(Icons.refresh), findsOneWidget);

    // 收尾：完成挂起的请求，避免测试结束时留下未触发的超时计时器
    never.complete(null);
    await tester.pump();
  });

  testWidgets('已连接：连接卡排在节点区之前，位置与未连接时相同', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStopped());
    final stoppedTop = tester.getTopLeft(find.byType(HomeConnect)).dy;

    await pumpHome(tester, proxyState: const ProxyStarted());
    final startedTop = tester.getTopLeft(find.byType(HomeConnect)).dy;

    expect(startedTop, stoppedTop);
    expect(startedTop, lessThan(tester.getTopLeft(find.byType(HomeProxies)).dy));
  });
}

/// 不触碰平台通道的空插件替身：4 条流返回空流。
class _NoopSingBox extends FlutterSingBox {
  @override
  Stream<ProxyState> get proxyStateStream => const Stream.empty();

  @override
  Stream<ClientClashMode> get clashModeStream => const Stream.empty();

  @override
  Stream<List<ClientGroup>> get groupStream => const Stream.empty();

  @override
  Stream<ClientStatus> get connectedStatusStream => const Stream.empty();
}

/// 只记录调用、不触碰平台通道的插件替身。
class _RecordingSingBox extends _NoopSingBox {
  _RecordingSingBox(this.calls);

  final List<String> calls;

  @override
  Future<void> startVpn() async => calls.add('startVpn');

  @override
  Future<void> stopVpn() async => calls.add('stopVpn');
}

/// 固定状态、真实处理命令事件的 VpnBloc 替身：UI 读到的永远是 [_state]，
/// 命令仍走真实处理链（因此 startVpn / stopVpn 调用可以被记录）。
class _StatefulFakeVpnBloc extends VpnBloc {
  _StatefulFakeVpnBloc(this._state, {FlutterSingBox? singBox})
    : super(singBox: singBox ?? _NoopSingBox());

  final VpnState _state;

  @override
  VpnState get state => _state;
}

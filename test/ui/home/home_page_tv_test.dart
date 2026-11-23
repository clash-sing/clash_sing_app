import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/home_page.dart';
import 'package:clash_sing_app/src/utils/local_network_permission.dart';
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/tv_mode_helper.dart';

/// HomePage 的 TV 分支测试：
/// 1. 未启动状态显示「点击连接」大开关；
/// 2. 运行中状态显示「已连接」且开关仍在（可停止）。
///
/// subscriptionItemVMProvider 刻意不 override——测试环境无 MMKV，provider
/// 会 AsyncError，这正是要验证的容忍路径（订阅摘要渲染占位而非抛错）。
void main() {
  setUp(() {
    // 订阅摘要占位路径：SubscriptionItemCubit 读不到仓库时落错误条目渲染
    // '--'（容忍路径），存储仍 mock 防真实 MMKV 访问
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });
  /// 强制 isTv=true 渲染 TV 形态（视口取 TV 尺度 1280x720）
  /// [permissionChecker] / [singBox] 不传即走真实实现；传入假实现用于断言
  /// 「先检查权限、再启动内核」的调用顺序。
  Future<void> pumpHome(
    WidgetTester tester, {
    required ProxyState proxyState,
    int profileId = 1,
    Future<bool> Function(BuildContext)? permissionChecker,
    Future<bool> Function(BuildContext)? localNetworkChecker,
    FlutterSingBox? singBox,
  }) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);

    final bloc = _StatefulFakeVpnBloc(
      VpnState(proxyState: proxyState),
      singBox: singBox ?? _NoopSingBox(),
    );
    bloc.add(const VpnInitRequested());
    addTearDown(bloc.close);

    final profileCubit = ProfileCubit(vpnBloc: bloc, initialProfileId: profileId);
    addTearDown(profileCubit.close);
    final subscriptionItemCubit = SubscriptionItemCubit();
    addTearDown(subscriptionItemCubit.close);

    final originalChecker = notificationPermissionChecker;
    if (permissionChecker != null) {
      notificationPermissionChecker = permissionChecker;
    }
    addTearDown(() => notificationPermissionChecker = originalChecker);
    final originalLocalNetworkChecker = localNetworkPermissionChecker;
    if (localNetworkChecker != null) {
      localNetworkPermissionChecker = localNetworkChecker;
    }
    addTearDown(
      () => localNetworkPermissionChecker = originalLocalNetworkChecker,
    );


    await tester.pumpWidget(
      MultiBlocProvider(
          providers: [
            BlocProvider<VpnBloc>.value(value: bloc),
            BlocProvider<ProfileCubit>.value(value: profileCubit),
            BlocProvider<SubscriptionItemCubit>.value(
              value: subscriptionItemCubit,
            ),
          ],
          child: MaterialApp(
            home: const HomePage(),
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
          ),
        ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  testWidgets('未启动状态显示「点击连接」大开关', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStopped());

    expect(find.byKey(const ValueKey('tv-power-button')), findsOneWidget);
    // 测试环境默认英文 locale，文案断言与 en arb 一致
    expect(find.text('Tap to Connect'), findsOneWidget);
    // 订阅摘要容忍 provider AsyncError：渲染占位而非抛错（容忍路径真实执行）
    expect(find.text('--'), findsOneWidget);
  });

  testWidgets('运行中状态显示「已连接」且开关可停止', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarted());

    expect(find.byKey(const ValueKey('tv-power-button')), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('停止态激活开关：先请求通知权限，再启动内核', (tester) async {
    // 断言的是调用顺序——「先检查、后启动」正是 TV 与手机端对齐的那一点
    final calls = <String>[];
    await pumpHome(
      tester,
      proxyState: const ProxyStopped(),
      permissionChecker: (context) async {
        calls.add('check');
        return true;
      },
      singBox: _RecordingSingBox(calls),
    );

    await tester.tap(find.byKey(const ValueKey('tv-power-button')));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(calls, ['check', 'startVpn']);
  });

  testWidgets('权限被拒不阻断启动：检查返回 false 仍要 startVpn', (tester) async {
    // 与手机端一致，返回值是 best-effort——不把权限当作启动前置条件
    final calls = <String>[];
    await pumpHome(
      tester,
      proxyState: const ProxyStopped(),
      permissionChecker: (context) async {
        calls.add('check');
        return false;
      },
      singBox: _RecordingSingBox(calls),
    );

    await tester.tap(find.byKey(const ValueKey('tv-power-button')));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(calls, ['check', 'startVpn']);
  });

  testWidgets('先请求通知权限、再请求本地网络权限，拒绝也启动内核', (tester) async {
    // 本地网络权限与通知权限同为 best-effort：先通知、后本地网络，两者都不阻断启动
    final calls = <String>[];
    await pumpHome(
      tester,
      proxyState: const ProxyStopped(),
      permissionChecker: (context) async {
        calls.add('notification');
        return true;
      },
      localNetworkChecker: (context) async {
        calls.add('localNetwork');
        return false;
      },
      singBox: _RecordingSingBox(calls),
    );

    await tester.tap(find.byKey(const ValueKey('tv-power-button')));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(calls, ['notification', 'localNetwork', 'startVpn']);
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
///
/// 继承 [_NoopSingBox] 保证 VpnBloc 初始化时订阅流不会访问平台通道。
class _RecordingSingBox extends _NoopSingBox {
  _RecordingSingBox(this.calls);

  final List<String> calls;

  @override
  Future<void> startVpn() async => calls.add('startVpn');

  @override
  Future<void> stopVpn() async => calls.add('stopVpn');
}

/// 固定状态、真实处理命令事件的 VpnBloc 替身：UI 读到的永远是 [_state]，
/// 命令仍走真实处理链（因此 startVpn 调用可以被 _RecordingSingBox 记录）。
class _StatefulFakeVpnBloc extends VpnBloc {
  _StatefulFakeVpnBloc(this._state, {FlutterSingBox? singBox})
    : super(singBox: singBox ?? _NoopSingBox());

  final VpnState _state;

  @override
  VpnState get state => _state;
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';

/// ProxiesPage 的 TV 分支测试：壳接入 tvUI 后，TV 形态渲染
/// 左组列表（`tv-group-item-N`）与分组的节点网格（`tv-proxy-card-<tag>`）。
///
/// 打开节点页时，右边先显示当前实际在用的节点所在的组，焦点落在正在用的节点上：
/// 换节点只需要方向键挪过去按确认。页头只留测速；排序方式放在高级设置里。
void main() {
  setUp(SettingsStorage.mockInit); // 注入 MemoryStorage,隔离 MMKV(页面读排序/视图设置)

  /// [chain] 是 GroupCubit 给的选中链路（默认组一路选下去），最后一组是正在用的节点所在的组
  Future<void> pumpProxies(WidgetTester tester, {ProxyState proxyState = const ProxyStarted(), List<String> chain = const ['-selector']}) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);

    final vpnBloc = _FixedVpnBloc(VpnState(proxyState: proxyState));
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 1);
    addTearDown(profileCubit.close);


    final proxiesCubit = _FakeProxiesCubit();
    addTearDown(proxiesCubit.close);
    final fixed = _buildState();
    final groupCubit = _FixedGroupCubit(GroupState(
      groups: [for (final tag in chain) fixed.groups.firstWhere((g) => g.tag == tag)],
    ));
    addTearDown(groupCubit.close);

    await tester.pumpWidget(MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpnBloc),
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<ProxiesCubit>.value(value: proxiesCubit),
          BlocProvider<GroupCubit>.value(value: groupCubit),
        ],
        child: MaterialApp(
          // 和 App 里一样放在焦点管理下，才看得出默认焦点落在哪里
          home: const TvFocusScope(child: ProxiesPage()),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  bool cardHasFocus(WidgetTester tester, String key) => Focus.of(
    tester.element(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TvSurface)).first),
  ).hasFocus;

  testWidgets('渲染组列表与当前分组的节点', (tester) async {
    await pumpProxies(tester);

    expect(find.byKey(const ValueKey('tv-group-item-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-proxy-card-节点A')), findsOneWidget);
  });

  testWidgets('打开时焦点落在正在用的节点上，不落在页头按钮或第一个节点上', (tester) async {
    await pumpProxies(tester);

    expect(cardHasFocus(tester, 'tv-proxy-card-节点B'), isTrue);
  });

  testWidgets('打开时右边显示正在用的节点所在的组（选中链路的最后一组）', (tester) async {
    await pumpProxies(tester, chain: ['-selector', '-other']);

    expect(find.byKey(const ValueKey('tv-proxy-card-节点C')), findsOneWidget);
    expect(cardHasFocus(tester, 'tv-proxy-card-节点C'), isTrue);
  });

  testWidgets('页头只有测速，没有排序', (tester) async {
    await pumpProxies(tester);

    expect(find.byKey(const ValueKey('tv-proxies-test')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-proxies-sort')), findsNothing);
  });

  testWidgets('没连接时写明连接后才能换节点', (tester) async {
    await pumpProxies(tester, proxyState: const ProxyStopped());

    final context = tester.element(find.byType(ProxiesPage));
    expect(find.text(S.of(context).nodesNotConnectedNote), findsOneWidget);
  });
}

/// 固定状态的 VpnBloc 替身
class _FixedVpnBloc extends VpnBloc {
  _FixedVpnBloc(this._fixed) : super(singBox: NoopFlutterSingBox());

  final VpnState _fixed;

  @override
  VpnState get state => _fixed;
}

/// 固定选中链路的 GroupCubit 替身
class _FixedGroupCubit extends GroupCubit {
  _FixedGroupCubit(this._fixed)
    : super(
        vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
        profileCubit: ProfileCubit(vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()), initialProfileId: 0),
        subscriptionItemCubit: SubscriptionItemCubit(),
      );

  final GroupState _fixed;

  @override
  GroupState get state => _fixed;
}

// 页面级依赖由 BlocProvider 提供，不再需要 StateWrapperVM 替身。

/// 手工构造两个 selector 分组：'-selector'（节点 A、B，选中 B）与 '-other'（节点 C，选中 C）
class _FakeProxiesCubit extends ProxiesCubit {
  _FakeProxiesCubit()
    : super(
        vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
        profileCubit: ProfileCubit(
          vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
          initialProfileId: 1,
        ),
        subscriptionItemCubit: SubscriptionItemCubit(),
        groupCubit: GroupCubit(
          vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
          profileCubit: ProfileCubit(
            vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
            initialProfileId: 0,
          ),
          subscriptionItemCubit: SubscriptionItemCubit(),
        ),
      );

  final ProxiesState _fixed = _buildState();

  @override
  ProxiesState get state => _fixed;
}

ProxiesState _buildState() {
  final items = [
    ClientGroupItem(tag: '节点A', type: OutboundType.selector, urlTestTime: 1000, urlTestDelay: 120),
    ClientGroupItem(tag: '节点B', type: OutboundType.selector, urlTestTime: 0, urlTestDelay: 0),
  ];
  final others = [
    ClientGroupItem(tag: '节点C', type: OutboundType.selector, urlTestTime: 0, urlTestDelay: 0),
  ];
  return ProxiesState(
    singBox: null,
    groups: [
      ClientGroup(
        tag: '-selector',
        type: OutboundType.selector,
        selectable: true,
        selected: '节点B',
        isExpand: false,
        items: items,
      ),
      ClientGroup(
        tag: '-other',
        type: OutboundType.selector,
        selectable: true,
        selected: '节点C',
        isExpand: false,
        items: others,
      ),
    ],
    groupItems: {...items, ...others},
  );
}
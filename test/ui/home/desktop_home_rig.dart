import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_connect_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc_provider.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_page_mobile.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/recording_vpn_bloc.dart';

class _FixedSubscriptionItemCubit extends SubscriptionItemCubit {
  _FixedSubscriptionItemCubit(this._state);

  SubscriptionItemsState _state;

  /// 每次更新的订阅 id，按先后。
  final List<int> syncCalls = [];

  /// 更新的结果；不给就是成功。
  Future<bool> Function()? onSync;

  @override
  SubscriptionItemsState get state => _state;

  @override
  Future<void> ensureLoaded(int profileId) async {}

  @override
  Future<bool> sync(int profileId, {bool silent = false, bool rerunIfInFlight = false, bool toast = true}) async {
    syncCalls.add(profileId);
    // 更新期间这一条的状态是 loading（条目原来有没有 profile 都照旧），和真的一样；
    // 更新完放回原来的条目，这一点和真的不同（真的成功时换成新条目，失败时记下原因）
    final before = _state.items[profileId];
    if (before != null) _put(profileId, before.copyWith(syncStatus: SyncStatus.loading));
    final ok = onSync == null ? true : await onSync!();
    if (before != null && !isClosed) _put(profileId, before);
    return ok;
  }

  void _put(int profileId, SubscriptionItemEntry entry) {
    _state = SubscriptionItemsState(items: {..._state.items, profileId: entry});
    emit(_state);
  }
}

class _FixedGroupCubit extends GroupCubit {
  _FixedGroupCubit(this._state, {required super.vpnBloc, required super.profileCubit, required super.subscriptionItemCubit});

  final GroupState _state;

  @override
  GroupState get state => _state;

  @override
  void refresh() {}

  @override
  void selectOutbound(String groupTag, String outboundTag) {}

  @override
  void testGroup({String? groupTag, void Function()? onFallback}) {}
}

/// 一个代理组加它的节点 [nodes]，第一个是选中的；[selectable] 为假时是自动选择组。
/// [nested]：代理组选中的是里面的一个组 inner，它的成员也是 [nodes]，能不能手动选和外层相反。
SingBox homeFixture({
  bool selectable = true,
  bool nested = false,
  List<String> nodes = const ['node-a', 'node-b', 'node-c'],
  String? routeFinal,
}) => SingBox.fromJson({
  'dns': <String, dynamic>{},
  'inbounds': <dynamic>[],
  'route': <String, dynamic>{'final': ?routeFinal},
  'outbounds': [
    {
      'type': selectable ? 'selector' : 'urltest',
      'tag': 'proxy',
      'outbounds': [if (nested) 'inner', ...nodes],
      if (selectable) 'default': nested ? 'inner' : nodes.first,
    },
    if (nested) {'type': selectable ? 'urltest' : 'selector', 'tag': 'inner', 'outbounds': nodes},
    for (final (i, tag) in nodes.indexed)
      {'type': 'socks', 'tag': tag, 'server': '192.0.2.1', 'server_port': i + 1},
  ],
});

/// 已连接的状态。
VpnState connectedState() => VpnState(
  proxyState: const ProxyStarted(),
  clashMode: ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: 'Rule'),
);

/// 鼠标操作的平台上的主页（放在桌面主框架的标记里），内核、订阅、代理组都用替身。
class DesktopHomeRig {
  DesktopHomeRig({
    int profileId = 1,
    SubscriptionItemEntry? entry,
    Future<IpModel?> Function()? ipLoader,
    bool selectable = true,
    bool nested = false,
    List<String> nodes = const ['node-a', 'node-b', 'node-c'],
  }) {
    final innerType = selectable ? OutboundType.urltest : OutboundType.selector;
    final items = [
      for (final tag in nodes) ClientGroupItem(tag: tag, type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0),
    ];
    profile = ProfileCubit(vpnBloc: vpn, initialProfileId: profileId);
    subscription = _FixedSubscriptionItemCubit(
      SubscriptionItemsState(
        items: {
          1:
              entry ??
              SubscriptionItemEntry(
                singBox: homeFixture(selectable: selectable, nested: nested, nodes: nodes),
                syncStatus: SyncStatus.success,
              ),
        },
      ),
    );
    group = _FixedGroupCubit(
      GroupState(
        groups: [
          ClientGroup(
            tag: 'proxy',
            type: selectable ? OutboundType.selector : OutboundType.urltest,
            selectable: selectable,
            selected: nested ? 'inner' : nodes.first,
            isExpand: false,
            items: [
              if (nested) ClientGroupItem(tag: 'inner', type: innerType, urlTestTime: 0, urlTestDelay: 0),
              ...items,
            ],
          ),
          if (nested)
            ClientGroup(
              tag: 'inner',
              type: innerType,
              selectable: !selectable,
              selected: nodes.first,
              isExpand: false,
              items: items,
            ),
        ],
        defaultGroup: 'proxy',
      ),
      vpnBloc: vpn,
      profileCubit: profile,
      subscriptionItemCubit: subscription,
    );
    proxies = HomeProxiesCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: subscription, groupCubit: group);
    connect = HomeConnectCubit(
      retryDelays: const [],
      loader: ipLoader ?? () async => IpModel(ip: '203.0.113.7', version: IpVersion.ipv4, countryCode: 'TH'),
    );
  }

  final vpn = RecordingVpnBloc();
  late final ProfileCubit profile;
  late final SubscriptionItemCubit subscription;

  /// 订阅更新被调用的次数和结果（见 [_FixedSubscriptionItemCubit]）。
  List<int> get syncCalls => (subscription as _FixedSubscriptionItemCubit).syncCalls;
  set onSync(Future<bool> Function()? value) => (subscription as _FixedSubscriptionItemCubit).onSync = value;
  late final GroupCubit group;
  late final HomeProxiesCubit proxies;
  late final HomeConnectCubit connect;
  final windowsService = WindowsServiceCubit(singBox: NoopFlutterSingBox());

  Future<void> dispose() async {
    await proxies.close();
    await windowsService.close();
    await connect.close();
    await group.close();
    await subscription.close();
    await profile.close();
    await vpn.close();
  }

  /// [stubNodes] 为假时节点列表用真的那一份（外面要给 ProxiesCubit）。
  /// [locale]、[textScale]：看字多的语言、系统字号调大时的排法。[phone]：放在手机的主框架里。
  Widget page({
    bool stubNodes = true,
    bool phone = false,
    VoidCallback? openLogs,
    Locale locale = const Locale('zh'),
    double textScale = 1,
  }) => MultiBlocProvider(
    providers: [
      VpnBlocProvider.value(value: vpn),
      BlocProvider<ProfileCubit>.value(value: profile),
      BlocProvider<SubscriptionItemCubit>.value(value: subscription),
      BlocProvider<GroupCubit>.value(value: group),
      BlocProvider<HomeProxiesCubit>.value(value: proxies),
      BlocProvider<HomeConnectCubit>.value(value: connect),
      BlocProvider<WindowsServiceCubit>.value(value: windowsService),
    ],
    child: MaterialApp(
      theme: lightTheme,
      locale: locale,
      localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
      supportedLocales: S.supportedLocales,
      builder: textScale == 1
          ? null
          : (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
      home: phone ? const MobileShellScope(child: HomePageMobile()) : DesktopShellScope(
        openLogs: openLogs,
        child: HomePageMobile(nodesPane: stubNodes ? const SizedBox.expand(key: ValueKey('nodes-stub')) : null),
      ),
    ),
  );
}

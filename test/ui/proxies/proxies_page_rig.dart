import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/recording_vpn_bloc.dart';

/// 两个可以手动选的分组：proxy（node-a、node-b、node-c）和 second（other-a、other-b）。
class _FixedProxiesCubit extends ProxiesCubit {
  _FixedProxiesCubit(VpnBloc vpn, ProfileCubit profile, SubscriptionItemCubit items)
    : super(
        vpnBloc: vpn,
        profileCubit: profile,
        subscriptionItemCubit: items,
        groupCubit: GroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: items),
      );

  static List<ClientGroupItem> _nodes(List<String> tags) => [
    for (final tag in tags) ClientGroupItem(tag: tag, type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0),
  ];

  static final _first = _nodes(['node-a', 'node-b', 'node-c']);
  static final _second = _nodes(['other-a', 'other-b']);

  @override
  ProxiesState get state => ProxiesState(
    groups: [
      ClientGroup(tag: 'proxy', type: OutboundType.selector, selectable: true, selected: 'node-a', isExpand: false, items: _first),
      ClientGroup(tag: 'second', type: OutboundType.selector, selectable: true, selected: 'other-a', isExpand: false, items: _second),
    ],
    groupItems: {..._first, ..._second},
  );

  @override
  void selectProxy({required String groupTag, required String outboundTag}) {}
}

/// 桌面主框架里完整的节点页，内核和代理组用替身。
class ProxiesPageRig {
  ProxiesPageRig() {
    profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    proxies = _FixedProxiesCubit(vpn, profile, items);
  }

  final vpn = RecordingVpnBloc();
  final items = SubscriptionItemCubit();
  late final ProfileCubit profile;
  late final ProxiesCubit proxies;

  Future<void> dispose() async {
    await proxies.close();
    await items.close();
    await profile.close();
    await vpn.close();
  }

  Future<void> pump(WidgetTester tester, {bool connected = true}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(700, 700);
    addTearDown(tester.view.reset);
    if (connected) vpn.push(const VpnState(proxyState: ProxyStarted()));
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpn),
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<ProxiesCubit>.value(value: proxies),
        ],
        child: MaterialApp(
          theme: lightTheme,
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: const DesktopShellScope(child: ProxiesPageMobile()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

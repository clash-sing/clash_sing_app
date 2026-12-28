import 'package:flutter/foundation.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/recording_vpn_bloc.dart';

String nodeName(int i) => 'node-${i.toString().padLeft(4, '0')}';

/// [n] 个节点的名字和延迟（0 是没测过）。
List<(String, int)> nodes(int n, [int Function(int i)? delay]) => [
  for (var i = 0; i < n; i++) (nodeName(i), delay?.call(i) ?? 0),
];

class _Profile extends ProfileCubit {
  _Profile(VpnBloc vpn) : super(vpnBloc: vpn, initialProfileId: 1);

  void use(int id) => emit(state.copyWith(profileId: id));
}

class _Proxies extends ProxiesCubit {
  _Proxies(VpnBloc vpn, ProfileCubit profile, SubscriptionItemCubit items)
    : super(
        vpnBloc: vpn,
        profileCubit: profile,
        subscriptionItemCubit: items,
        groupCubit: GroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: items),
      );

  void show(Map<String, List<(String, int)>> groups) {
    final all = <ClientGroupItem>{};
    emit(
      ProxiesState(
        groups: [
          for (final MapEntry(key: tag, value: members) in groups.entries)
            () {
              final items = [
                for (final (name, delay) in members)
                  ClientGroupItem(
                    tag: name,
                    type: groups.containsKey(name) ? OutboundType.selector : OutboundType.socks,
                    urlTestTime: delay == 0 ? 0 : 1,
                    urlTestDelay: delay,
                  ),
              ];
              all.addAll(items);
              return ClientGroup(
                tag: tag,
                type: OutboundType.selector,
                selectable: true,
                selected: members.first.$1,
                isExpand: false,
                items: items,
              );
            }(),
        ],
        groupItems: all,
      ),
    );
  }
}

/// 节点很多的节点页，滚动用的。代理组和节点由 [show] 给。
class ProxiesScrollRig {
  final vpn = RecordingVpnBloc();
  final items = SubscriptionItemCubit();
  late final _Profile _profile = _Profile(vpn);
  late final _Proxies _proxies = _Proxies(vpn, _profile, items);

  /// 这一页在不在前面（被别的页盖着时是 false）。
  final front = ValueNotifier(true);

  /// 打开以后、上一次 [takeBuilt] 以后排了多少行。
  int _built = 0;

  int takeBuilt() {
    final n = _built;
    _built = 0;
    return n;
  }

  /// 组名 → 节点。节点的名字和别的组同名时是嵌套的代理组。
  void show(Map<String, List<(String, int)>> groups) => _proxies.show(groups);

  /// 换成编号是 [id] 的订阅。
  void useProfile(int id) => _profile.use(id);

  /// [shell]：带侧栏的框架（桌面、平板）；否则是手机。[page] 不给时是完整的节点页。
  Future<void> open(
    WidgetTester tester,
    Map<String, List<(String, int)>> groups, {
    Size size = const Size(900, 700),
    double textScale = 1,
    bool shell = true,
    Widget page = const ProxiesPageMobile(),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.reset);
    vpn.push(const VpnState(proxyState: ProxyStarted()));
    show(groups);
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is ProxyTile) _built++;
    };
    addTearDown(() async {
      debugOnRebuildDirtyWidget = null;
      await _proxies.close();
      await items.close();
      await _profile.close();
      await vpn.close();
    });
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpn),
          BlocProvider<ProfileCubit>.value(value: _profile),
          BlocProvider<ProxiesCubit>.value(value: _proxies),
        ],
        child: MaterialApp(
          // 主题只建一次，平台停在先跑的那个测试上：换成这一个的，滚动的手感才对
          theme: lightTheme.copyWith(platform: defaultTargetPlatform),
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: ValueListenableBuilder(
            valueListenable: front,
            child: shell ? DesktopShellScope(child: page) : page,
            builder: (context, on, child) => Offstage(
              offstage: !on,
              child: TickerMode(enabled: on, child: child!),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    takeBuilt();
  }
}

Finder get nodeList => find.byWidgetPredicate((w) => w is ListView || w is GridView);

ScrollPosition nodePosition(WidgetTester tester) =>
    tester.state<ScrollableState>(find.descendant(of: nodeList, matching: find.byType(Scrollable))).position;

/// 完整露出来的节点里，最上面一排的名字（单列时是一个），从左到右。一个都看不见时是空的。
List<String> topNodes(WidgetTester tester) {
  if (nodeList.evaluate().isEmpty) return const [];
  final view = tester.getRect(nodeList);
  final seen = <(double, String)>[];
  for (final element in find.byType(ProxyTile).evaluate()) {
    final box = element.renderObject! as RenderBox;
    final y = box.localToGlobal(Offset.zero).dy;
    if (y >= view.top - 0.5 && y + box.size.height <= view.bottom + 0.5) seen.add((y, (element.widget as ProxyTile).name));
  }
  if (seen.isEmpty) return const [];
  final top = seen.map((e) => e.$1).reduce((a, b) => a < b ? a : b);
  return [
    for (final (y, name) in seen)
      if ((y - top).abs() < 0.5) name,
  ];
}

/// 接下来的 [count] 帧里，每一帧最上面一排的节点。
Future<List<List<String>>> framesOfTop(WidgetTester tester, [int count = 40]) async => [
  for (var i = 0; i < count; i++) ...[
    await (() async {
      await tester.pump(const Duration(milliseconds: 16));
      return topNodes(tester);
    })(),
  ],
];

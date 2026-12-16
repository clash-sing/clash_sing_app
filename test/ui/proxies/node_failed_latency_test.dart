import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/utils/node_delay_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/recording_vpn_bloc.dart';
import 'proxies_page_rig.dart';

/// 一个手动选择组：node-a，和落到 node-b 的自动选择组 auto。
class _Proxies extends ProxiesCubit {
  _Proxies(RecordingVpnBloc vpn, ProfileCubit profile, SubscriptionItemCubit items)
    : _vpn = vpn,
      super(
        vpnBloc: vpn,
        profileCubit: profile,
        subscriptionItemCubit: items,
        groupCubit: GroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: items),
      );

  final RecordingVpnBloc _vpn;

  /// 显示的一律是 [show] 给的，不从订阅配置算。
  @override
  void refresh() {}

  /// 内核推来分组状态：node-b 的测速记录是 [time]、[delay]。[onGroup] 为真时分组那一行带着
  /// 同一条记录（内核按它落到的节点报），为假时它自己没有记录。
  void show({required int time, required int delay, required bool onGroup}) {
    ClientGroupItem item(String tag, String type, {bool record = false}) =>
        ClientGroupItem(tag: tag, type: type, urlTestTime: record ? time : 0, urlTestDelay: record ? delay : 0);
    final auto = item('auto', OutboundType.urltest, record: onGroup);
    final a = item('node-a', OutboundType.socks);
    final b = item('node-b', OutboundType.socks, record: true);
    ClientGroup group(String tag, String type, String selected, List<ClientGroupItem> items) => ClientGroup(
      tag: tag,
      type: type,
      selectable: type == OutboundType.selector,
      selected: selected,
      isExpand: false,
      items: items,
    );
    final groups = [
      group('proxy', OutboundType.selector, 'node-a', [a, b, auto]),
      group('auto', OutboundType.urltest, 'node-b', [b]),
    ];
    _vpn.push(VpnState(proxyState: const ProxyStarted(), groups: groups));
    emit(ProxiesState(groups: groups, groupItems: {a, b, auto}));
  }

  /// 手动选择组里有一个选中「直连」的分组。直连出站不在 groupItems 和分组成员里（见 ProxiesCubit）。
  void showDirect() {
    final policy = ClientGroupItem(tag: 'policy', type: OutboundType.selector, urlTestTime: 0, urlTestDelay: 0);
    ClientGroup group(String tag, String selected, List<ClientGroupItem> items) => ClientGroup(
      tag: tag,
      type: OutboundType.selector,
      selectable: true,
      selected: selected,
      isExpand: false,
      items: items,
    );
    emit(
      ProxiesState(
        groups: [
          group('proxy', 'policy', [policy]),
          group('policy', 'direct', const []),
        ],
        groupItems: {policy},
      ),
    );
  }
}

Widget _page(VpnBloc vpn, ProfileCubit profile, ProxiesCubit proxies) => MultiBlocProvider(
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
    home: const Scaffold(body: ProxiesPageMobile()),
  ),
);

/// 逐个测速时某个节点测不通：节点页上它那一块马上写「超时」，不等整组测速的估算时间；
/// 别的节点照旧。
void main() {
  setUp(SettingsStorage.mockInit);

  testWidgets('测不通的节点马上写「超时」，别的节点不受影响', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final rig = ProxiesPageRig();
    addTearDown(rig.dispose);
    try {
      await rig.pump(tester, connected: true);
      expect(find.text('超时'), findsNothing, reason: '前提：还没测');
      latencyVerdicts.markNodeFailed('node-b');
      await tester.pump();
      expect(find.text('超时'), findsOneWidget);
      // 换一次范围，撤下结论和它排着的到期通知
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final onGroup in [true, false]) {
    testWidgets('测不通、内核里还留着上一次的延迟：节点和落到它的分组都写「超时」，推来新的记录后写新延迟'
        '（分组那一行${onGroup ? '带着同一条记录' : '自己没有记录'}）', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(700, 700);
      addTearDown(tester.view.reset);
      final vpn = RecordingVpnBloc();
      final items = SubscriptionItemCubit();
      final profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
      final proxies = _Proxies(vpn, profile, items)..show(time: 100, delay: 88, onGroup: onGroup);
      final testing = GroupCubit(
        vpnBloc: vpn,
        profileCubit: profile,
        subscriptionItemCubit: items,
        delayProbe: () =>
            (tag) async => tag == 'node-b' ? const NodeDelayFailed() : const NodeDelayOk(50),
      );
      addTearDown(() async {
        latencyVerdicts.useScope(Object());
        await testing.close();
        await proxies.close();
        await profile.close();
        await items.close();
        await vpn.close();
      });
      await tester.pumpWidget(_page(vpn, profile, proxies));
      await tester.pumpAndSettle();
      Finder on(String name, String text) => find.descendant(
        of: find.byWidgetPredicate((w) => w is ProxyTile && w.name == name),
        matching: find.text(text, findRichText: true),
      );
      for (final name in ['node-b', 'auto']) {
        expect(on(name, '88 ms'), findsOneWidget, reason: '前提：$name 显示上一次的延迟');
      }

      testing.testGroup(groupTag: 'proxy');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      for (final name in ['node-b', 'auto']) {
        expect(on(name, '超时'), findsOneWidget, reason: '本轮测不通，$name 没有写「超时」');
        expect(on(name, '88 ms'), findsNothing, reason: '本轮测不通，$name 还写着上一次的延迟');
        expect(find.bySemanticsLabel(RegExp('$name.*超时')), findsOneWidget, reason: '$name 的读屏没有读「超时」');
      }
      expect(on('node-a', '超时'), findsNothing, reason: '测通的节点写了「超时」');

      proxies.show(time: 101, delay: 66, onGroup: onGroup);
      await tester.pumpAndSettle();
      for (final name in ['node-b', 'auto']) {
        expect(on(name, '超时'), findsNothing, reason: '测通以后 $name 还写着「超时」');
        expect(on(name, '66 ms'), findsOneWidget, reason: '测通以后 $name 没有写新延迟');
      }
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });
  }

  testWidgets('分组选中的是直连、直连测不通：分组那一行写「超时」', (tester) async {
    final vpn = RecordingVpnBloc()..push(const VpnState(proxyState: ProxyStarted()));
    final items = SubscriptionItemCubit();
    final profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    final proxies = _Proxies(vpn, profile, items)..showDirect();
    addTearDown(() async {
      latencyVerdicts.useScope(Object());
      await proxies.close();
      await profile.close();
      await items.close();
      await vpn.close();
    });
    await tester.pumpWidget(_page(vpn, profile, proxies));
    await tester.pumpAndSettle();
    final row = find.byWidgetPredicate((w) => w is ProxyTile && w.name == 'policy');
    expect(row, findsOneWidget);
    latencyVerdicts.markNodeFailed('direct');
    await tester.pumpAndSettle();
    expect(find.descendant(of: row, matching: find.text('超时')), findsOneWidget);
    latencyVerdicts.useScope(Object());
    await tester.pumpAndSettle();
  });
}

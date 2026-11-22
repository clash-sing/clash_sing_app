import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc() : super(singBox: NoopFlutterSingBox());

  // ignore: invalid_use_of_visible_for_testing_member
  void push(VpnState s) => emit(s);
}

ClientGroupItem _item(String tag, String type) =>
    ClientGroupItem(tag: tag, type: type, urlTestTime: 1, urlTestDelay: 123);

/// 一个手动选的组，里面有一个嵌套的组和一个节点，都测过速。
class _FakeProxiesCubit extends ProxiesCubit {
  _FakeProxiesCubit(VpnBloc vpn, ProfileCubit profile, SubscriptionItemCubit items)
    : super(
        vpnBloc: vpn,
        profileCubit: profile,
        subscriptionItemCubit: items,
        groupCubit: GroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: items),
      );

  final picked = <(String, String)>[];

  static final _groups = [
    ClientGroup(
      tag: 'mix',
      type: OutboundType.selector,
      selectable: true,
      selected: 'node-a',
      isExpand: false,
      items: [_item('auto', OutboundType.urltest), _item('node-a', OutboundType.socks)],
    ),
    ClientGroup(
      tag: 'auto',
      type: OutboundType.urltest,
      selectable: false,
      selected: 'node-a',
      isExpand: false,
      items: [_item('node-a', OutboundType.socks)],
    ),
  ];

  @override
  ProxiesState get state => ProxiesState(groups: _groups, groupItems: {for (final g in _groups) ...?g.items});

  @override
  void selectProxy({required String groupTag, required String outboundTag}) => picked.add((groupTag, outboundTag));
}

/// 鼠标操作的平台、单列：行尾「›」的可点范围不伸进延迟那一列。
void main() {
  late _FakeVpnBloc vpn;
  late ProfileCubit profile;
  late SubscriptionItemCubit items;
  late _FakeProxiesCubit proxies;

  setUp(() {
    SettingsStorage.mockInit();
    vpn = _FakeVpnBloc();
    profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    items = SubscriptionItemCubit();
    proxies = _FakeProxiesCubit(vpn, profile, items);
  });

  tearDown(() async {
    proxiesFocusGroup.value = null;
    await proxies.close();
    await items.close();
    await profile.close();
    await vpn.close();
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(700, 700);
    addTearDown(tester.view.reset);
    vpn.push(const VpnState(proxyState: ProxyStarted()));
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

  Finder latencyOf(String name) => find.descendant(
    of: find.byWidgetPredicate((w) => w is ProxyTile && w.name == name),
    matching: find.byType(LatencyText),
  );

  testWidgets('带「›」的嵌套组那一行：延迟数字和「›」的可点范围不重叠，点数字的最右边是选这一行', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(tester);
      final open = find.byKey(const ValueKey('proxy-open-auto'));
      expect(open, findsOneWidget);
      // 节点页收到「打开哪个组」的请求就拿走、换到那个组：看列出来的是哪个组的行
      List<String> rows() => tester.widgetList<ProxyTile>(find.byType(ProxyTile)).map((t) => t.name).toList();
      expect(rows(), ['auto', 'node-a']);
      final number = tester.getRect(latencyOf('auto'));
      final hit = tester.getRect(open);
      expect(number.overlaps(hit), isFalse, reason: '「›」的可点范围伸进了延迟那一列：数字 $number，可点范围 $hit');

      // 点数字最右边的一个像素：选中这一行，不是打开这个组
      await tester.tapAt(Offset(number.right - 1, number.center.dy));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(rows(), ['auto', 'node-a'], reason: '点延迟数字的最右边打开了这个组');
      expect(proxies.picked, [('mix', 'auto')]);

      // 「›」自己照常：换到那个组，列出来的是它里面的节点
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(rows(), ['node-a']);
      expect(proxies.picked, [('mix', 'auto')]);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('列头的「延迟」和每一行的延迟数字右边对齐：有「›」的行、没有的行都一样', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(tester);
      final header = tester.getRect(find.text('延迟'));
      expect(tester.getRect(latencyOf('auto')).right, moreOrLessEquals(header.right, epsilon: 0.01));
      expect(tester.getRect(latencyOf('node-a')).right, moreOrLessEquals(header.right, epsilon: 0.01));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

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
import 'package:flutter/services.dart';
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

/// 一个可以手动选的分组，六个节点；记下选了谁。
class _FakeProxiesCubit extends ProxiesCubit {
  _FakeProxiesCubit(VpnBloc vpn, ProfileCubit profile, SubscriptionItemCubit items)
    : super(
        vpnBloc: vpn,
        profileCubit: profile,
        subscriptionItemCubit: items,
        groupCubit: GroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: items),
      );

  final picked = <(String, String)>[];

  static final _items = [
    for (var i = 0; i < 6; i++)
      ClientGroupItem(tag: 'node-$i', type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0),
  ];

  @override
  ProxiesState get state => ProxiesState(
    groups: [
      ClientGroup(
        tag: 'proxy',
        type: OutboundType.selector,
        selectable: true,
        selected: 'node-0',
        isExpand: false,
        items: _items,
      ),
    ],
    groupItems: _items.toSet(),
  );

  @override
  void selectProxy({required String groupTag, required String outboundTag}) => picked.add((groupTag, outboundTag));
}

/// 桌面主框架里的节点页：搜索框的键盘，和窗口窄的时候排序、视图的去处。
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
    await proxies.close();
    await items.close();
    await profile.close();
    await vpn.close();
  });

  Future<void> pump(WidgetTester tester, {double width = 700}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 700);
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

  final search = find.byKey(const ValueKey('proxies-search'));

  testWidgets('搜索框是空的时候按回车：不换节点', (tester) async {
    await pump(tester);
    await tester.tap(search);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(proxies.picked, isEmpty);
  });

  testWidgets('输入以后按回车：选列出来的第一个', (tester) async {
    await pump(tester);
    await tester.enterText(find.descendant(of: search, matching: find.byType(TextField)), 'node-3');
    await tester.pump();
    expect(find.byType(ProxyTile), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(proxies.picked, [('proxy', 'node-3')]);
  });

  testWidgets('在搜索框里按向下键：焦点直接到第一个节点，不停在代理组标签上', (tester) async {
    await pump(tester);
    await tester.tap(search);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(focused.findAncestorWidgetOfExactType<ProxyTile>(), isNotNull, reason: '焦点不在节点块上');
    expect(focused.findAncestorWidgetOfExactType<ProxyTile>()!.name, 'node-0');
  });

  testWidgets('窗口够宽：排序和视图在工具栏里，没有「…」', (tester) async {
    await pump(tester);
    expect(find.byKey(const ValueKey('proxies-sort-inline')), findsOneWidget);
    expect(find.byKey(const ValueKey('proxies-view-inline')), findsOneWidget);
    expect(find.byKey(const ValueKey('proxies-more')), findsNothing);
  });

  testWidgets('窗口窄到放不下排序和视图：它们让出去，留一颗「…」能进原来的面板', (tester) async {
    for (final width in [400.0, 460.0]) {
      await pump(tester, width: width);
      expect(find.byKey(const ValueKey('proxies-view-inline')), findsNothing, reason: '宽 $width');
      expect(find.byKey(const ValueKey('proxies-more')), findsOneWidget, reason: '宽 $width');
      await tester.tap(find.byKey(const ValueKey('proxies-more')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('proxies-sort')), findsOneWidget, reason: '宽 $width');
      await tester.pumpWidget(const SizedBox());
    }
  });
}

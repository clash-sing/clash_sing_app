import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/tray_binding.dart';
import 'package:clash_sing_app/src/desktop/tray_menu_model.dart';
import 'package:clash_sing_app/src/desktop/tray_service.dart';
import 'package:clash_sing_app/src/ui/main/destop/main_page_desktop.dart' show desktopProxiesRequest;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/recording_vpn_bloc.dart';

/// 只管「现在的分组是什么样」和「收到了哪些选节点的请求」。
class _FakeGroupCubit extends Cubit<GroupState> implements GroupCubit {
  _FakeGroupCubit() : super(const GroupState());

  final List<(String, String)> picked = [];

  void push(List<ClientGroup> groups) => emit(GroupState(groups: groups, defaultGroup: groups.first.tag));

  @override
  void selectOutbound(String groupTag, String outboundTag) => picked.add((groupTag, outboundTag));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Windows 托盘菜单的「下一个节点 / 选节点」：点了做什么，换成以后在哪里说。
void main() {
  late RecordingVpnBloc vpn;
  late ProfileCubit profile;
  late _FakeGroupCubit groups;
  TrayMenuModel? model;
  Future<void> Function()? tapNode;
  late int proxiesRequests;
  void onProxies() => proxiesRequests++;

  setUp(() {
    vpn = RecordingVpnBloc();
    profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    groups = _FakeGroupCubit();
    model = null;
    tapNode = null;
    proxiesRequests = 0;
    desktopProxiesRequest.addListener(onProxies);
    trayWindowVisible = () => true;
    traySync =
        (
          TrayMenuModel m, {
          required Future<void> Function(TrayPowerAction action) onPower,
          required Future<void> Function(String mode) onMode,
          required Future<void> Function() onNode,
        }) {
          model = m;
          tapNode = onNode;
        };
  });

  tearDown(() async {
    traySync = TrayService.instance.sync;
    trayWindowVisible = windowOnScreen;
    desktopProxiesRequest.removeListener(onProxies);
    await groups.close();
    await profile.close();
    await vpn.close();
  });

  ClientGroup group(String selected) => ClientGroup(
    tag: 'proxy',
    type: 'selector',
    selectable: true,
    selected: selected,
    isExpand: false,
    items: [
      for (final (tag, type) in [('auto', 'urltest'), ('node-a', 'vmess'), ('node-b', 'vmess')])
        ClientGroupItem(tag: tag, type: type, urlTestTime: 0, urlTestDelay: 0),
    ],
  );

  Future<void> pump(WidgetTester tester, {String selected = 'node-a'}) async {
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpn),
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<GroupCubit>.value(value: groups),
        ],
        child: MaterialApp(
          scaffoldMessengerKey: scaffoldMessengerKey,
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: const TrayBinding(child: Scaffold(body: SizedBox())),
        ),
      ),
    );
    vpn.push(
      VpnState(
        proxyState: const ProxyStarted(),
        clashMode: ClientClashMode(modes: const ['Rule', 'Direct'], currentMode: 'Rule'),
      ),
    );
    groups.push([group(selected)]);
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  testWidgets('点「下一个节点」：换默认组的下一个节点；内核换好以后才说「已换到」，提示文字跟着变', (tester) async {
    await pump(tester);
    expect(model!.nodeLabel, '下一个节点');
    expect(model!.tooltip, endsWith('node-a'));
    await tapNode!();
    await settle(tester);
    expect(groups.picked, [('proxy', 'node-b')]);
    expect(find.textContaining('已换到'), findsNothing, reason: '内核还没换过去');
    groups.push([group('node-b')]);
    await settle(tester);
    expect(find.text('已换到 node-b'), findsOneWidget);
    expect(model!.tooltip, endsWith('node-b'));
    expect(proxiesRequests, 0);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }, variant: windows);

  testWidgets('窗口收着：照样换，不留提示条', (tester) async {
    trayWindowVisible = () => false;
    await pump(tester);
    await tapNode!();
    groups.push([group('node-b')]);
    await settle(tester);
    expect(groups.picked, [('proxy', 'node-b')]);
    expect(find.textContaining('已换到'), findsNothing);
    expect(model!.tooltip, endsWith('node-b'));
  }, variant: windows);

  testWidgets('在界面里自己选节点：托盘不说「已换到」', (tester) async {
    await pump(tester);
    groups.push([group('node-b')]);
    await settle(tester);
    expect(find.textContaining('已换到'), findsNothing);
  }, variant: windows);

  testWidgets('正在用自动选择：「选节点」，点了打开节点页，不替用户换', (tester) async {
    await pump(tester, selected: 'auto');
    expect(model!.nodeLabel, '选节点');
    await tapNode!();
    await tester.pump();
    expect(proxiesRequests, 1);
    expect(groups.picked, isEmpty);
  }, variant: windows);

  testWidgets('别的平台：菜单里没有这一项，提示文字也不变', (tester) async {
    await pump(tester);
    expect(model!.nodeLabel, isNull);
    expect(model!.tooltip, 'Clash Sing · 已连接 · 规则');
  }, variant: const TargetPlatformVariant({TargetPlatform.macOS, TargetPlatform.android}));
}

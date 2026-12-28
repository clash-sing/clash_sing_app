import 'dart:async';

import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/desktop/initial_window.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_connect_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc_provider.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/home/mobile/status_word.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_group_picker.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_page_mobile.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:clash_sing_app/src/utils/node_delay_test.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/widgets/flag_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/menu_semantics.dart';

/// 主页整页的测试：代理组开合时页面怎么跟着走、出口 IP 胶囊、刷新键。
///
/// 搭法：内核、订阅、代理组用替身，`HomeProxiesCubit` 和 `HomeConnectCubit` 用真的
/// （前者从替身派生，后者注入取数函数）。页面放在 `MobileShellScope` 里，和在手机
/// 主框架里一样给悬浮栏留白。

class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc() : super(singBox: NoopFlutterSingBox());

  // ignore: invalid_use_of_visible_for_testing_member
  void push(VpnState s) => emit(s);

  /// 页面发过来的请求，按先后。
  final events = <VpnEvent>[];

  @override
  void onEvent(VpnEvent event) {
    events.add(event);
    super.onEvent(event);
  }
}

class _FakeProfileCubit extends ProfileCubit {
  _FakeProfileCubit(VpnBloc vpn, {int profileId = 1}) : super(vpnBloc: vpn, initialProfileId: profileId);
}

class _FakeSubscriptionItemCubit extends SubscriptionItemCubit {
  _FakeSubscriptionItemCubit(this._state);

  SubscriptionItemsState _state;

  @override
  SubscriptionItemsState get state => _state;

  @override
  Future<void> ensureLoaded(int profileId) async {}

  /// 页面要求更新的订阅，按先后。
  final synced = <int>[];

  /// 给了就让更新挂着：条目先变成「更新中」（和真的一样，上一次的失败原因留着），这个完成了才算结束。
  Completer<bool>? hold;

  @override
  Future<bool> sync(int profileId, {bool silent = false, bool rerunIfInFlight = false, bool toast = true}) async {
    synced.add(profileId);
    final pending = hold;
    if (pending == null) return true;
    final entry = _state.items[profileId]!;
    _state = SubscriptionItemsState(items: {..._state.items, profileId: entry.copyWith(syncStatus: SyncStatus.loading)});
    emit(_state);
    return pending.future;
  }
}

class _FakeGroupCubit extends GroupCubit {
  _FakeGroupCubit(this._state, {required super.vpnBloc, required super.profileCubit, required super.subscriptionItemCubit});

  GroupState _state;

  @override
  GroupState get state => _state;

  /// 换一个状态推给界面（测速的结果回来了）。
  void push(GroupState next) {
    _state = next;
    // ignore: invalid_use_of_visible_for_testing_member
    emit(next);
  }

  @override
  void refresh() {}

  @override
  void selectOutbound(String groupTag, String outboundTag) {}

  /// 页面发起测速的次数。
  int tests = 0;

  /// 页面交给测速的回调：真的退回内核整组测速时调用。测试里手动调用它，模拟退回了整组测速。
  void Function()? onFallback;

  @override
  void testGroup({String? groupTag, void Function()? onFallback}) {
    tests++;
    this.onFallback = onFallback;
  }
}

int _nodeCount = 14;

/// 一个 selector 组加 14 个节点：展开的代理组有 7 行，超过它最多露出的三行半。
SingBox _fixture([String groupTag = 'proxy']) => SingBox.fromJson({
  'dns': <String, dynamic>{},
  'inbounds': <dynamic>[],
  'route': <String, dynamic>{},
  'outbounds': [
    {
      'type': 'selector',
      'tag': groupTag,
      'outbounds': [for (var i = 0; i < _nodeCount; i++) 'node-$i'],
      'default': 'node-0',
    },
    for (var i = 0; i < _nodeCount; i++) {'type': 'socks', 'tag': 'node-$i', 'server': '127.0.0.1', 'server_port': i + 1},
  ],
});

VpnState _connected() => VpnState(
  proxyState: const ProxyStarted(),
  clashMode: ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: 'Rule'),
);

class _Rig {
  Locale locale = const Locale('zh');

  /// 放在桌面主框架里（品牌、状态词、电源键都在侧栏）。
  bool desktop = false;

  /// 用深色主题搭页面。
  bool dark = false;
  _Rig({
    Future<IpModel?> Function()? ipLoader,
    SubscriptionItemEntry? entry,
    String groupTag = 'proxy',
    int profileId = 1,
    GroupState? groupState,
  }) {
    profile = _FakeProfileCubit(vpn, profileId: profileId);
    subscription = _FakeSubscriptionItemCubit(
      SubscriptionItemsState(
        items: {1: entry ?? SubscriptionItemEntry(singBox: _fixture(groupTag), syncStatus: SyncStatus.success)},
      ),
    );
    group = _FakeGroupCubit(
      groupState ?? GroupState(
        groups: [
          ClientGroup(
            tag: groupTag,
            type: OutboundType.selector,
            selectable: true,
            selected: 'node-0',
            isExpand: false,
            items: [
              for (var i = 0; i < _nodeCount; i++)
                ClientGroupItem(tag: 'node-$i', type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0),
            ],
          ),
        ],
        defaultGroup: groupTag,
      ),
      vpnBloc: vpn,
      profileCubit: profile,
      subscriptionItemCubit: subscription,
    );
    proxies = HomeProxiesCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: subscription, groupCubit: group);
    this.ipLoader = ipLoader ?? () async => IpModel(ip: '203.0.113.7', version: IpVersion.ipv4, countryCode: 'TH');
    connect = HomeConnectCubit(
      // 页面测试不测自动重试（见 home_connect_cubit_test.dart）：不排定时器
      retryDelays: const [],
      loader: () {
        ipCalls++;
        return this.ipLoader();
      },
    );
  }

  final vpn = _FakeVpnBloc();
  late final _FakeProfileCubit profile;
  late final _FakeSubscriptionItemCubit subscription;
  late final _FakeGroupCubit group;
  late final HomeProxiesCubit proxies;
  late final HomeConnectCubit connect;

  /// 主页会读它（Windows 上的系统服务状态）；在测试机上是「不适用」。
  final windowsService = WindowsServiceCubit(singBox: NoopFlutterSingBox());

  /// 取出口 IP 的函数：测试里可以换。
  late Future<IpModel?> Function() ipLoader;
  int ipCalls = 0;

  Future<void> dispose() async {
    await proxies.close();
    await windowsService.close();
    await connect.close();
    await group.close();
    await subscription.close();
    await profile.close();
    await vpn.close();
  }

  /// 电脑上主页右边那一栏放什么：测试里放一个占位，不带整个节点页。
  Widget? nodesPane;

  Widget page() => MultiBlocProvider(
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
      theme: appTheme(dark ? Brightness.dark : Brightness.light, connected: vpn.state.proxyState is ProxyStarted),
      locale: locale,
      localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
      supportedLocales: S.supportedLocales,
      home: desktop
          ? DesktopShellScope(child: HomePageMobile(nodesPane: nodesPane))
          : const MobileShellScope(child: HomePageMobile()),
    ),
  );
}

void main() {
  setUp(SettingsStorage.mockInit);

  /// 手机竖屏的尺寸。高度取得让「收起时内容比屏幕矮、展开后超出」成立（每条测试里会核对）。
  void phone(WidgetTester tester, {double height = 600}) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(390, height);
    addTearDown(tester.view.reset);
  }

  Future<_Rig> open(
    WidgetTester tester, {
    bool connected = true,
    double height = 600,
    Future<IpModel?> Function()? ipLoader,
    SubscriptionItemEntry? entry,
    String groupTag = 'proxy',
    Locale? locale,
    int nodes = 14,
    GroupState? groupState,
  }) async {
    _nodeCount = nodes;
    addTearDown(() => _nodeCount = 14);
    phone(tester, height: height);
    final rig = _Rig(ipLoader: ipLoader, entry: entry, groupTag: groupTag, groupState: groupState);
    if (locale != null) rig.locale = locale;
    addTearDown(rig.dispose);
    if (connected) rig.vpn.push(_connected());
    await tester.pump();
    await tester.pumpWidget(rig.page());
    return rig;
  }

  // 主页自己的滚动位置（展开的代理组里还有一个滚动区，排在后面）
  ScrollPosition pageScroll(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(of: find.byType(SingleChildScrollView).first, matching: find.byType(Scrollable)).first,
      )
      .position;

  final groupTile = find.byKey(const ValueKey('group-tile'));
  final modes = find.byType(ClashModeSwitch);

  /// 出站模式那一排的底边最低能到哪里：屏幕底减去给悬浮栏留的空白。
  /// （不能用滚动区自己的底边：内容比屏幕矮时滚动区只有内容那么高。）
  double floor(WidgetTester tester) => tester.view.physicalSize.height / tester.view.devicePixelRatio - kBarClearance;

  /// 一帧一帧走完一段动画，每一帧调用 [each]。返回每一帧页面的滚动位置。
  Future<List<double>> frames(WidgetTester tester, {int count = 40, void Function()? each}) async {
    final pixels = <double>[];
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      each?.call();
      pixels.add(pageScroll(tester).pixels);
    }
    return pixels;
  }

  testWidgets('系统关了动画：断开时出口那一行右边的网速直接撤掉，不淡出', (tester) async {
    phone(tester);
    final rig = _Rig();
    addTearDown(rig.dispose);
    rig.vpn.push(_connected());
    await tester.pump();
    await tester.pumpWidget(
      MediaQuery(data: const MediaQueryData(size: Size(390, 600), disableAnimations: true), child: rig.page()),
    );
    await tester.pumpAndSettle();
    final speed = find.byKey(const ValueKey('strip-speed'));
    expect(speed, findsOneWidget);
    rig.vpn.push(const VpnState());
    // 状态送到页面、页面重建各一帧
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(speed, findsNothing);
  });

  testWidgets('在桌面主框架里：主页不画自己的页头和电源键（都在侧栏），换成和别的页一样的标题', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 500);
    addTearDown(tester.view.reset);
    final rig = _Rig()..desktop = true;
    addTearDown(rig.dispose);
    rig.vpn.push(_connected());
    await tester.pump();
    await tester.pumpWidget(rig.page());
    await tester.pumpAndSettle();
    expect(find.byType(PowerButton), findsNothing);
    expect(find.text('Clash Sing'), findsNothing);
    expect(find.text('已连接'), findsNothing);
    expect(find.text('主页'), findsOneWidget);
    // 内容不自己居中：左边贴着页面边距
    expect(tester.getRect(find.byKey(const ValueKey('home-subscription'))).left, 14);
  });

  group('鼠标操作的平台上的主页：状态带、一排、节点', () {
    const status = ValueKey('home-status');
    const nodes = ValueKey('home-nodes');

    Future<_Rig> open(WidgetTester tester, double width, {SubscriptionItemEntry? entry}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 700);
      addTearDown(tester.view.reset);
      final rig = _Rig(entry: entry)
        ..desktop = true
        ..nodesPane = const SizedBox.expand(key: ValueKey('nodes-stub'));
      addTearDown(rig.dispose);
      rig.vpn.push(_connected());
      await tester.pump();
      await tester.pumpWidget(rig.page());
      await tester.pumpAndSettle();
      return rig;
    }

    Rect rectOf(WidgetTester tester, String key) => tester.getRect(find.byKey(ValueKey(key)));

    for (final width in [700.0, 1400.0]) {
      testWidgets('内容宽 $width：网速曲线左右都画到内容区的边上；「断开」和出站模式那一排也靠到右边（节点宽了排成多列）', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        try {
          await open(tester, width);
          final wave = rectOf(tester, 'home-wave');
          expect(wave.left, 0);
          expect(wave.width, width);
          // 按钮的边离内容区右边 14，文字的边离 24
          expect(rectOf(tester, 'home-disconnect').right, width - 14);
          expect(tester.getRect(find.byKey(status)).right, width - 14);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }

    testWidgets('看到了这一次连接的开始：读数那一行的右边写「本次」连了多久、用了多少，靠内容区右边 24（文字的边）', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      LiveTraffic.since.value = DateTime.now().subtract(const Duration(minutes: 3));
      addTearDown(() => LiveTraffic.since.value = null);
      try {
        // 窗口窄时（内容区 540）也写得全
        await open(tester, 540);
        final usage = find.descendant(of: find.byKey(const ValueKey('home-band')), matching: find.byType(SessionUsage));
        expect(usage, findsOneWidget);
        final speed = rectOf(tester, 'home-speed');
        for (final line in tester.widgetList<Text>(find.descendant(of: usage, matching: find.byType(Text)))) {
          final rect = tester.getRect(find.byWidget(line));
          expect(rect.right, closeTo(540 - 24, 4), reason: line.data);
          expect(rect.top, greaterThanOrEqualTo(speed.top), reason: line.data);
          expect(rect.bottom, lessThanOrEqualTo(speed.bottom), reason: line.data);
        }
        expect(find.text('本次 3 分钟'), findsOneWidget);
        // 两行都写得全，不截断
        for (final line in tester.renderObjectList<RenderParagraph>(find.descendant(of: usage, matching: find.byType(RichText)))) {
          expect(line.didExceedMaxLines, isFalse);
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('App 打开时已经连着（没看到这一次连接的开始）：没有「本次」，两个网速占满那一行', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, 540);
        expect(LiveTraffic.since.value, isNull);
        expect(find.descendant(of: find.byKey(const ValueKey('home-band')), matching: find.byType(SessionUsage)), findsNothing);
        final speed = rectOf(tester, 'home-speed');
        // 左右都留 24：文字的边
        expect(speed.left, 24);
        expect(speed.right, closeTo(540 - 24, 0.5));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('页面开着时看到连接开始、又清掉：「本次」跟着出现和消失，两个网速的右边跟着让出和收回', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => LiveTraffic.since.value = null);
      try {
        await open(tester, 1400);
        final usage = find.descendant(of: find.byKey(const ValueKey('home-band')), matching: find.byType(SessionUsage));
        const edge = 1400.0 - 24;
        expect(usage, findsNothing, reason: '前提：没看到连接开始时没有「本次」');
        expect(rectOf(tester, 'home-speed').right, closeTo(edge, 0.5));
        LiveTraffic.since.value = DateTime.now().subtract(const Duration(minutes: 3));
        await tester.pump();
        expect(usage, findsOneWidget, reason: '页面开着时看到连接开始，没有画「本次」');
        expect(rectOf(tester, 'home-speed').right, lessThan(edge - 100), reason: '有「本次」时网速没有让出右边');
        LiveTraffic.since.value = null;
        await tester.pump();
        expect(usage, findsNothing, reason: '清掉连接开始以后「本次」还在');
        expect(rectOf(tester, 'home-speed').right, closeTo(edge, 0.5), reason: '没有「本次」时网速的右边没有收回');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('窗口够宽：最上面是节点名（这一页最大的字）和「断开」，下面一行是「已连接」和订阅；再下面是两个网速和整宽的曲线；然后是出站模式和出口、整宽的节点', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, 900);
        final node = rectOf(tester, 'home-node');
        final speed = rectOf(tester, 'home-speed');
        final cells = tester.getRect(find.byKey(status));
        final list = tester.getRect(find.byKey(nodes));
        expect(node.top, lessThan(40));
        expect(find.text('主页'), findsNothing);
        final band = rectOf(tester, 'home-band');
        expect(band.top, 0);
        expect(band.width, 900);
        // 这一块没有自己的底色：连没连上由窗口的外框说
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('home-band')),
            matching: find.byWidgetPredicate(
              (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).gradient != null,
            ),
          ),
          findsNothing,
        );
        // 曲线在两个读数的下面，左右铺满内容区
        final wave = rectOf(tester, 'home-wave');
        expect(wave.left, band.left);
        expect(wave.width, band.width);
        expect(wave.bottom, band.bottom);
        expect(wave.top, greaterThanOrEqualTo(speed.bottom));
        expect(speed.top, greaterThanOrEqualTo(node.bottom));
        expect(speed.left, node.left, reason: '读数和节点名左边对齐');
        expect(find.descendant(of: find.byKey(const ValueKey('home-speed')), matching: find.text('下载')), findsOneWidget);
        expect(find.descendant(of: find.byKey(const ValueKey('home-speed')), matching: find.text('上传')), findsOneWidget);
        // 节点名是最大的字，可以折两行；「已连接」在它下面，是品牌蓝
        final name = tester.widget<Text>(find.byKey(const ValueKey('home-node-name')));
        expect(name.style!.fontSize, 24);
        expect(name.maxLines, 2);
        final state = tester.widget<Text>(find.byKey(const ValueKey('home-state')));
        expect(state.data, '已连接');
        expect(state.style!.color, AppTone.brand);
        expect(rectOf(tester, 'home-state').top, greaterThanOrEqualTo(rectOf(tester, 'home-node-name').bottom));
        // 不写「当前节点」，也不写协议
        expect(find.textContaining('当前节点'), findsNothing);
        expect(find.descendant(of: find.byKey(const ValueKey('home-band')), matching: find.textContaining('socks')), findsNothing);
        // 右上角有「断开」，能点；右边和下面模式那一排停在同一条线上（窗口宽时两者都停在表宽处）
        final off = rectOf(tester, 'home-disconnect');
        expect((off.right - cells.right).abs(), lessThanOrEqualTo(2));
        expect(off.left, greaterThanOrEqualTo(node.right));
        expect(off.bottom, lessThanOrEqualTo(speed.top));
        expect(
          tester.getSemantics(find.descendant(of: find.byKey(const ValueKey('home-disconnect')), matching: find.text('断开'))).getSemanticsData().hasAction(SemanticsAction.tap),
          isTrue,
        );
        // 平时就有底色：这一块右上角只有它一个，没有底看不出是一颗键
        final offShape = tester
            .widgetList<Container>(
              find.descendant(of: find.byKey(const ValueKey('home-disconnect')), matching: find.byType(Container)),
            )
            .map((c) => c.decoration)
            .whereType<ShapeDecoration>()
            .single;
        expect(offShape.color!.a, 1);
        // 下一排：出站模式在左，出口在右
        expect(cells.top, greaterThanOrEqualTo(band.bottom));
        expect(cells.height, lessThan(70));
        expect(rectOf(tester, 'home-strip').left, greaterThan(rectOf(tester, 'home-mode').right));
        expect(cells.contains(rectOf(tester, 'home-mode').center), isTrue);
        expect(cells.contains(rectOf(tester, 'home-strip').center), isTrue);
        expect(find.byKey(const ValueKey('home-subscription')), findsNothing);
        expect(find.byKey(const ValueKey('home-mode-hint')), findsOneWidget);
        // 节点用满宽度，占掉剩下的高度
        expect(list.top, greaterThanOrEqualTo(cells.bottom));
        expect(list.width, greaterThan(850));
        expect(list.height, greaterThan(300));
        expect(find.byKey(const ValueKey('group-tile')), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('节点名自己带国旗：国旗单独放大放在最前面，名字里不重复；不带国旗的不画', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final rig = await open(tester, 900);
        const flag = ValueKey('home-node-flag');
        expect(find.byKey(flag), findsNothing);
        // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
        rig.proxies.emit(
          rig.proxies.state.copyWith(
            selectedGroupItem: ClientGroupItem(tag: '🇯🇵 示例 01 | 专线', type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0),
          ),
        );
        await tester.pumpAndSettle();
        final badge = tester.widget<FlagBadge>(find.byKey(flag));
        expect(badge.flag, '🇯🇵');
        expect(badge.fontSize, 44);
        // 是一张图，不跟着系统文字放大
        expect(badge.textScaler, TextScaler.noScaling);
        // Windows 上画随包的图
        final image = tester.widget<Image>(find.descendant(of: find.byKey(flag), matching: find.byType(Image)));
        expect((image.image as AssetImage).assetName, 'assets/flags/jp.png');
        final name = tester.widget<Text>(find.byKey(const ValueKey('home-node-name')));
        expect(name.textSpan!.toPlainText(), startsWith('示例 01'));
        expect(name.textSpan!.toPlainText(), contains('专线'));
        expect(tester.getRect(find.byKey(flag)).right, lessThan(rectOf(tester, 'home-node-name').left));
        expect(find.bySemanticsLabel(RegExp('已连接.*示例 01')), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('状态带里的「断开」：点了发出的是断开请求，不是连接请求', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final rig = await open(tester, 900);
        rig.vpn.events.clear();
        await tester.tap(find.byKey(const ValueKey('home-disconnect')));
        await tester.pump();
        expect(rig.vpn.events.whereType<VpnStopRequested>(), hasLength(1));
        expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
        await tester.pumpAndSettle();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('状态带里写订阅：窗口最窄、流量用完、系统文字放大时这一行不溢出，用完写短的说法', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final soon = DateTime.now().add(const Duration(days: 23, hours: 2));
        final rig = await open(
          tester,
          494,
          entry: SubscriptionItemEntry(
            profile: ProfileEntry(
              id: 1,
              userOrder: 0,
              name: '一个名字很长很长很长的示例订阅',
              url: 'https://example.com/sub',
              expireAt: soon.millisecondsSinceEpoch ~/ 1000,
              uploadBytes: 0,
              downloadBytes: 100 * 1024 * 1024 * 1024,
              totalBytes: 100 * 1024 * 1024 * 1024,
            ),
            singBox: _fixture(),
            syncStatus: SyncStatus.error,
            failure: SyncFailure.timeout,
          ),
        );
        expect(tester.takeException(), isNull);
        final line = find.byKey(const ValueKey('home-sub-line'));
        final used = tester.widget<Text>(find.descendant(of: line, matching: find.text('流量已用完')));
        // 用完是红的
        final tone = AppTone.of(tester.element(line));
        expect(used.style!.color, tone.bad);
        expect(tester.getRect(line).right, lessThanOrEqualTo(rectOf(tester, 'home-disconnect').left));
        // 更新失败写在下面一行，仍在带里
        final failedNote = rectOf(tester, 'home-sub-failed');
        expect(failedNote.top, greaterThanOrEqualTo(tester.getRect(line).bottom));
        expect(rectOf(tester, 'home-band').contains(failedNote.center), isTrue);
        // 写明是订阅的事；不是这一页的警报：不用红色
        final note = find.descendant(of: find.byKey(const ValueKey('home-sub-failed')), matching: find.textContaining('订阅上次更新失败'));
        expect(note, findsOneWidget);
        expect(tester.widget<Text>(note).style!.color, isNot(tone.bad));
        expect(
          find.descendant(of: find.byKey(const ValueKey('home-sub-failed')), matching: find.byIcon(CsIcons.syncProblem)),
          findsOneWidget,
        );
        // 旁边能直接重试
        final retry = find.byKey(const ValueKey('home-sub-retry'));
        expect(tester.getSemantics(retry).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        await tester.tap(retry);
        await tester.pump();
        expect(rig.subscription.synced, [1]);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('状态带里写订阅：名字、剩余流量、到期', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final soon = DateTime.now().add(const Duration(days: 23, hours: 2));
        await open(
          tester,
          900,
          entry: SubscriptionItemEntry(
            profile: ProfileEntry(
              id: 1,
              userOrder: 0,
              name: '示例订阅',
              url: 'https://example.com/sub',
              expireAt: soon.millisecondsSinceEpoch ~/ 1000,
              uploadBytes: 0,
              downloadBytes: 20 * 1024 * 1024 * 1024,
              totalBytes: 100 * 1024 * 1024 * 1024,
            ),
            singBox: _fixture(),
            syncStatus: SyncStatus.success,
          ),
        );
        final line = find.byKey(const ValueKey('home-sub-line'));
        expect(rectOf(tester, 'home-band').contains(tester.getCenter(line)), isTrue);
        expect(find.descendant(of: line, matching: find.textContaining('示例订阅', findRichText: true)), findsOneWidget);
        expect(find.descendant(of: line, matching: find.text('剩余 80 GB')), findsOneWidget);
        // 订阅跟在「已连接」的后面，同一行；是小字
        expect(tester.getCenter(line).dy, closeTo(rectOf(tester, 'home-state').center.dy, 2));
        expect(rectOf(tester, 'home-sub-name').left, greaterThan(rectOf(tester, 'home-state').right));
        expect(tester.widget<Text>(find.byKey(const ValueKey('home-sub-name'))).data, '示例订阅');
        // 窗口够宽：订阅名、流量、到期都写得全，没有被截断
        for (final t in tester.widgetList<Text>(find.descendant(of: line, matching: find.byType(Text)))) {
          final box = tester.renderObject<RenderParagraph>(find.descendant(of: find.byWidget(t), matching: find.byType(RichText)));
          expect(box.didExceedMaxLines, isFalse, reason: t.data);
        }
        // 天数按日期算，和现在是几点有关：23 或 24
        expect(find.descendant(of: line, matching: find.textContaining(RegExp(r'^2[34] 天后到期$'))), findsOneWidget);
        // 读屏读得到
        expect(find.bySemanticsLabel(RegExp('已连接.*示例订阅.*剩余 80 GB.*天后到期')), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('最窄的窗口：订阅名跟着「已连接」，流量和到期在下面一行，都写得全', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(
          tester,
          minimumWindowSize.width - DesktopSidebar.railWidth,
          entry: SubscriptionItemEntry(
            profile: ProfileEntry(
              id: 1,
              userOrder: 0,
              name: 'sub-a',
              url: 'https://example.com/sub',
              expireAt: DateTime.now().add(const Duration(days: 23, hours: 2)).millisecondsSinceEpoch ~/ 1000,
              uploadBytes: 0,
              downloadBytes: 20 * 1024 * 1024 * 1024,
              totalBytes: 100 * 1024 * 1024 * 1024,
            ),
            singBox: _fixture(),
            syncStatus: SyncStatus.success,
          ),
        );
        final name = find.byKey(const ValueKey('home-sub-name'));
        expect(
          tester.renderObject<RenderParagraph>(find.descendant(of: name, matching: find.byType(RichText))).didExceedMaxLines,
          isFalse,
        );
        final left = tester.getRect(find.text('剩余 80 GB'));
        expect(left.top, greaterThanOrEqualTo(tester.getRect(name).bottom));
        expect(left.left, rectOf(tester, 'home-state').left);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('状态带里写订阅：没有流量和到期信息时只写名字', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(
          tester,
          900,
          entry: SubscriptionItemEntry(
            profile: const ProfileEntry(id: 1, userOrder: 0, name: '示例订阅', url: 'https://example.com/sub'),
            singBox: _fixture(),
            syncStatus: SyncStatus.success,
          ),
        );
        final line = find.byKey(const ValueKey('home-sub-line'));
        expect(find.descendant(of: line, matching: find.textContaining('示例订阅', findRichText: true)), findsOneWidget);
        expect(find.descendant(of: line, matching: find.textContaining('剩余')), findsNothing);
        expect(find.descendant(of: line, matching: find.textContaining('到期')), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('出站模式和代理组标签、侧栏是同一种写法：没选中的只有字，没有底色块', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, 900);
        final mode = find.byKey(const ValueKey('mode-tiles'));
        expect(mode, findsOneWidget);
        expect(
          find.descendant(of: mode, matching: find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('slide-grid-card-'))),
          findsNothing,
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('连接中：按钮写「取消」，点了发出的是停止请求；正在断开时不能点', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final rig = await open(tester, 610);
        rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
        await tester.pump();
        // 从已连接换到没连接的版式有一段过渡：等它走完
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('连接中'), findsOneWidget);
        final button = find.byKey(const ValueKey('home-idle-connect'));
        expect(find.descendant(of: button, matching: find.text('取消')), findsOneWidget);
        // 转圈在「连接中」三个字旁边，不在「取消」这颗键里（在键里读起来像「正在取消」）
        expect(find.descendant(of: button, matching: find.byType(CircularProgressIndicator)), findsNothing);
        final spin = tester.getRect(find.byKey(const ValueKey('home-idle-progress')));
        final word = tester.getRect(find.text('连接中'));
        expect(spin.right, lessThanOrEqualTo(word.left));
        expect(spin.center.dy, closeTo(word.center.dy, 3));
        // 状态词仍在页面正中：转圈不把它挤偏
        expect(word.center.dx, closeTo(tester.getRect(find.byKey(const ValueKey('home-idle'))).center.dx, 1));
        final node = tester.getSemantics(button);
        expect(node.label, '取消连接');
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        rig.vpn.events.clear();
        await tester.tap(button);
        await tester.pump();
        expect(rig.vpn.events.whereType<VpnStopRequested>(), hasLength(1));
        expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
        rig.vpn.push(const VpnState(proxyState: ProxyStopping()));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.getSemantics(button).getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
        rig.vpn.push(const VpnState());
        await tester.pumpAndSettle();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('双击「连接」：第二下落在刚换出来的「取消」上，不算取消；过一会儿再点才算', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      var now = DateTime.now();
      connectClock = () => now;
      addTearDown(() => connectClock = DateTime.now);
      try {
        final rig = await open(tester, 610);
        rig.vpn.push(const VpnState());
        await tester.pumpAndSettle();
        rig.vpn.events.clear();
        final button = find.byKey(const ValueKey('home-idle-connect'));
        await tester.tap(button);
        await tester.pump();
        await tester.pump();
        expect(rig.vpn.events.whereType<VpnStartRequested>(), hasLength(1));
        rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        now = now.add(const Duration(milliseconds: 200));
        await tester.tap(button);
        await tester.pump();
        expect(rig.vpn.events.whereType<VpnStopRequested>(), isEmpty);
        now = now.add(const Duration(seconds: 1));
        await tester.tap(button);
        await tester.pump();
        expect(rig.vpn.events.whereType<VpnStopRequested>(), hasLength(1));
        rig.vpn.push(const VpnState());
        await tester.pumpAndSettle();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('点了「连接」、前置检查还没走完：已经写「连接中」，按钮是「取消」；取消后检查走完也不发启动请求', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      var now = DateTime.now();
      connectClock = () => now;
      final gate = Completer<void>();
      freshGate = () => gate.future;
      addTearDown(() {
        connectClock = DateTime.now;
        freshGate = ensureSubscriptionFresh;
      });
      try {
        final rig = await open(tester, 610);
        rig.vpn.push(const VpnState());
        await tester.pumpAndSettle();
        rig.vpn.events.clear();
        final button = find.byKey(const ValueKey('home-idle-connect'));
        await tester.tap(button);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
        expect(find.text('连接中'), findsOneWidget);
        expect(find.descendant(of: button, matching: find.text('取消')), findsOneWidget);
        // 双击的第二下落在刚换出来的「取消」上：不算
        now = now.add(const Duration(milliseconds: 200));
        await tester.tap(button);
        await tester.pump();
        expect(find.text('连接中'), findsOneWidget);
        now = now.add(const Duration(seconds: 1));
        await tester.tap(button);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('未连接'), findsOneWidget);
        expect(find.descendant(of: button, matching: find.text('连接')), findsOneWidget);
        gate.complete();
        await tester.pump();
        await tester.pump();
        expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
        expect(rig.vpn.events.whereType<VpnStopRequested>(), isEmpty);
        await tester.pumpAndSettle();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('前置检查里取消以后又点「连接」：接着原来那一次走，只发一次启动请求', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      var now = DateTime.now();
      connectClock = () => now;
      final gate = Completer<void>();
      var gateCalls = 0;
      freshGate = () {
        gateCalls++;
        return gate.future;
      };
      addTearDown(() {
        connectClock = DateTime.now;
        freshGate = ensureSubscriptionFresh;
      });
      try {
        final rig = await open(tester, 610);
        rig.vpn.push(const VpnState());
        await tester.pumpAndSettle();
        rig.vpn.events.clear();
        final button = find.byKey(const ValueKey('home-idle-connect'));
        await tester.tap(button);
        await tester.pump();
        now = now.add(const Duration(seconds: 1));
        await tester.tap(button);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('未连接'), findsOneWidget);
        await tester.tap(button);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('连接中'), findsOneWidget);
        gate.complete();
        await tester.pump();
        await tester.pump();
        expect(gateCalls, 1);
        expect(rig.vpn.events.whereType<VpnStartRequested>(), hasLength(1));
        // 请求发出去、内核还没有反应的这一小段：仍然写「连接中」
        expect(find.text('连接中'), findsOneWidget);
        rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
        await tester.pump();
        expect(connectPreparing.value, isFalse);
        rig.vpn.push(const VpnState());
        await tester.pump();
        await tester.pump(const Duration(seconds: 4));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('深色、没连接：出口那一行的刷新键有看得见的底（不和内容面同色）', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(610, 700);
        addTearDown(tester.view.reset);
        final rig = _Rig()
          ..desktop = true
          ..dark = true
          ..nodesPane = const SizedBox.expand(key: ValueKey('nodes-stub'));
        addTearDown(rig.dispose);
        await tester.pumpWidget(rig.page());
        await tester.pumpAndSettle();
        final body = find.byKey(const ValueKey('exit-ip-refresh-body'));
        expect(body, findsOneWidget);
        final tone = AppTone.of(tester.element(body));
        final fill = (tester.widget<Container>(body).decoration as BoxDecoration).color;
        expect(fill, isNot(tone.card));
        expect(fill, DesktopLook.fill(tone));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('没连接：用键盘走到「连接」时，按钮外面有一圈看得见的焦点框', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final rig = await open(tester, 610);
        rig.vpn.push(const VpnState());
        await tester.pumpAndSettle();
        final button = find.byKey(const ValueKey('home-idle-connect'));
        final ring = find.descendant(of: button, matching: find.byType(FocusOutline));
        expect(ring, findsOneWidget);
        Border? border() => (tester
                    .widget<DecoratedBox>(find.descendant(of: ring, matching: find.byType(DecoratedBox)).first)
                    .decoration
                as BoxDecoration)
            .border as Border?;
        expect(border(), isNull);
        for (var i = 0; i < 12 && border() == null; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(border(), isNotNull);
        // 框在深蓝的按钮外面（中间隔一圈），不是画在深蓝上
        final fill = tester.getRect(find.descendant(of: button, matching: find.byType(InkWell)));
        expect(tester.getRect(ring).width, greaterThanOrEqualTo(fill.width + 6));
        await tester.pumpAndSettle();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('没连接、当前订阅更新失败：最下面一行写明是订阅的事，不用红色，能重试', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final rig = await open(
          tester,
          700,
          entry: SubscriptionItemEntry(
            profile: ProfileEntry(id: 1, userOrder: 0, name: '示例订阅', url: 'https://example.com/sub'),
            singBox: _fixture(),
            syncStatus: SyncStatus.error,
            failure: SyncFailure.timeout,
          ),
        );
        rig.vpn.push(const VpnState());
        await tester.pumpAndSettle();
        final idle = find.byKey(const ValueKey('home-idle'));
        final note = find.descendant(of: idle, matching: find.textContaining('订阅上次更新失败'));
        expect(note, findsOneWidget);
        final tone = AppTone.of(tester.element(idle));
        expect(tester.widget<Text>(note).style!.color, isNot(tone.bad));
        // 这一行够宽：订阅名和原因都写得全，不截断
        expect(tester.renderObject<RenderParagraph>(find.descendant(of: idle, matching: find.text('示例订阅'))).didExceedMaxLines, isFalse);
        expect(tester.renderObject<RenderParagraph>(note).didExceedMaxLines, isFalse);
        await tester.tap(find.descendant(of: idle, matching: find.byKey(const ValueKey('home-sub-retry'))));
        await tester.pump();
        expect(rig.subscription.synced, [1]);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('重试进行中：那一行留着（不先消失再出现），「重试」暂时不能点', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final rig = await open(
          tester,
          700,
          entry: SubscriptionItemEntry(
            profile: ProfileEntry(id: 1, userOrder: 0, name: '示例订阅', url: 'https://example.com/sub'),
            singBox: _fixture(),
            syncStatus: SyncStatus.error,
            failure: SyncFailure.timeout,
          ),
        );
        // 从「更新失败」出发：那一行在，「重试」能点
        final line = find.byKey(const ValueKey('home-sub-failed'));
        final retry = find.byKey(const ValueKey('home-sub-retry'));
        expect(line, findsOneWidget);
        expect(tester.getSemantics(retry).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        final top = tester.getTopLeft(line);

        // 点「重试」，更新挂着：条目从「失败」变成「更新中」，每一帧那一行都在原处
        final hold = Completer<bool>();
        rig.subscription.hold = hold;
        await tester.tap(retry);
        expect(rig.subscription.synced, [1]);
        expect(rig.subscription.state.entryOf(1)!.syncStatus, SyncStatus.loading);
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(line, findsOneWidget, reason: '重试开始后第 ${i + 1} 帧那一行不见了');
          expect(tester.getTopLeft(line), top);
        }
        // 在途时「重试」不能点，再点不发第二次
        expect(tester.getSemantics(retry).getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
        await tester.tap(retry, warnIfMissed: false);
        await tester.pump();
        expect(rig.subscription.synced, [1], reason: '更新还没结束时又发了一次');
        hold.complete(false);
        await tester.pump();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('连上的那一下：旧的淡出、新的淡入，途中两种版式都在；走完只剩已连接的', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final rig = await open(tester, 900);
        rig.vpn.push(const VpnState());
        await tester.pumpAndSettle();
        rig.vpn.push(_connected());
        await tester.pump();
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(find.byKey(const ValueKey('home-idle')), findsOneWidget);
        expect(find.byKey(const ValueKey('home-band')), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('home-idle')), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('没连接：不是已连接的灰色版。中间一组——标志、状态、连接按钮；没有状态带，没有节点列表', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final rig = await open(tester, 610);
        rig.vpn.push(const VpnState());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final idle = rectOf(tester, 'home-idle');
        final logo = rectOf(tester, 'home-idle-logo');
        final button = rectOf(tester, 'home-idle-connect');
        // 标志在上，按钮在下，都在页面的中线上
        expect(logo.center.dx, closeTo(idle.center.dx, 1));
        expect(button.center.dx, closeTo(idle.center.dx, 1));
        expect(button.top, greaterThan(logo.bottom + 40));
        expect(find.text('未连接'), findsOneWidget);
        expect(find.byKey(const ValueKey('home-band')), findsNothing);
        expect(find.byKey(const ValueKey('home-wave')), findsNothing);
        expect(find.byKey(nodes), findsNothing);
        // 读屏：连接按钮能点
        final node = tester.getSemantics(find.byKey(const ValueKey('home-idle-connect')));
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        // 正在断开：状态词不是「连接中」
        rig.vpn.push(const VpnState(proxyState: ProxyStopping()));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('连接中'), findsNothing);
        // 写的是状态（「正在断开」），不是动作
        expect(find.text('正在断开'), findsOneWidget);
        expect(find.text('断开连接'), findsNothing);
        rig.vpn.push(const VpnState());
        await tester.pumpAndSettle();
        // 出口还在（没连接时它是本机的出口），在这一页的底下
        expect(rectOf(tester, 'home-strip').top, greaterThan(button.bottom));
        // 连接失败：原因写在中间（有固定说法的类别写固定说法：规则集下载失败写下一步）
        rig.vpn.push(const VpnState().copyWith(failure: VpnErrorKind.ruleSetDownload));
        await tester.pumpAndSettle();
        expect(find.text('连接失败'), findsOneWidget);
        expect(find.descendant(of: find.byKey(const ValueKey('home-idle')), matching: find.text('首次连接要下载分流规则，没有下载下来：检查网络后重试。')), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('最窄的窗口（内容区是窗口减去图标侧栏）：已连接写得全，出站模式每一格写得下一行', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, minimumWindowSize.width - DesktopSidebar.railWidth);
        expect(tester.takeException(), isNull);
        expect(tester.renderObject<RenderParagraph>(find.byKey(const ValueKey('home-state'))).didExceedMaxLines, isFalse);
        // 说明写在下面一行时，这一排空着的地方都给开关，不留给说明
        expect(rectOf(tester, 'home-mode').width, greaterThan(110));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('窄窗口没连接：「连接后使用」和节点名放得下时都写全，不先截断前半句', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final rig = await open(tester, 400);
        // 换一次模式，让页面记下当前节点
        rig.vpn.push(
          rig.vpn.state.copyWith(
            clashMode: ClientClashMode(modes: const ['Rule', 'direct', 'global'], currentMode: ClashMode.global),
          ),
        );
        await tester.pumpAndSettle();
        rig.vpn.push(rig.vpn.state.copyWith(proxyState: const ProxyStopped()));
        await tester.pumpAndSettle();
        final line = find.byKey(const ValueKey('home-idle-node'));
        expect(tester.widget<Text>(line).textSpan!.toPlainText(), contains('连接后使用'));
        expect(tester.renderObject<RenderParagraph>(find.descendant(of: line, matching: find.byType(RichText))).didExceedMaxLines, isFalse);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    for (final width in [448.0, 494.0, 520.0, 560.0]) {
      testWidgets('桌面框架最窄的一段（内容区 $width 宽）：第二排不溢出，出口在出站模式右边', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        try {
          await open(tester, width);
          expect(tester.takeException(), isNull);
          expect(rectOf(tester, 'home-strip').left, greaterThanOrEqualTo(rectOf(tester, 'home-mode').right));
          expect(rectOf(tester, 'home-strip').right, lessThanOrEqualTo(width));
          // 节点名不整体缩小
          expect(find.descendant(of: find.byKey(const ValueKey('home-node')), matching: find.byType(FittedBox)), findsNothing);
          expect(rectOf(tester, 'home-disconnect').right, lessThanOrEqualTo(width));
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }

    testWidgets('默认大小的窗口（内容区约 610 宽）：放得下，不溢出；网速、出站模式、出口都在', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, 610);
        expect(tester.takeException(), isNull);
        for (final k in ['home-node', 'home-speed', 'home-mode', 'home-strip']) {
          expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
        }
        // 出口在出站模式右边，都在这一排里
        expect(rectOf(tester, 'home-strip').left, greaterThan(rectOf(tester, 'home-mode').right));
        expect(tester.getRect(find.byKey(status)).contains(rectOf(tester, 'home-strip').center), isTrue);
        final cells = tester.getRect(find.byKey(status));
        final list = tester.getRect(find.byKey(nodes));
        expect(list.top, greaterThanOrEqualTo(cells.bottom));
        expect(list.height, greaterThan(300));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    // 醒着的猫（logo.svg）是「已连接」，和 Windows 的托盘图标一样；侧栏里的是品牌标志，不跟状态。没连着的几种情形都画睡着的那一只，
    // 一样大、一样淡，换状态时不跳
    for (final (name, profileId, state) in [
      ('未连接', 7, const VpnState()),
      ('连接中', 7, const VpnState(proxyState: ProxyStarting())),
      ('连接失败', 7, const VpnState().copyWith(failure: VpnErrorKind.ruleSetDownload)),
      ('还没有订阅', 0, const VpnState()),
    ]) {
      testWidgets('$name：中间画睡着的猫，比文字淡', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        try {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(900, 700);
          addTearDown(tester.view.reset);
          final rig = _Rig(profileId: profileId)
            ..desktop = true
            ..nodesPane = const SizedBox.expand(key: ValueKey('nodes-stub'));
          addTearDown(rig.dispose);
          rig.vpn.push(state);
          await tester.pumpWidget(rig.page());
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          final cat = find.byWidgetPredicate((w) =>
              w is SvgPicture && w.bytesLoader is SvgAssetLoader && (w.bytesLoader as SvgAssetLoader).assetName.contains('/logo'));
          expect(cat, findsOneWidget);
          final picture = tester.widget<SvgPicture>(cat);
          expect((picture.bytesLoader as SvgAssetLoader).assetName, 'assets/images/logo-asleep.svg');
          expect(tester.getSize(cat), const Size(72, 72));
          final tone = AppTone.of(tester.element(cat));
          expect(picture.colorFilter, ColorFilter.mode(tone.sel.withValues(alpha: .5), BlendMode.srcIn));
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }

    testWidgets('没有订阅：和没连接是同一个版式——标志、「还没有订阅」、一句说明、一颗「添加订阅」；没有状态带和列表', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(700, 700);
        addTearDown(tester.view.reset);
        final rig = _Rig(profileId: 0)
          ..desktop = true
          ..nodesPane = const SizedBox.expand(key: ValueKey('nodes-stub'));
        addTearDown(rig.dispose);
        await tester.pumpWidget(rig.page());
        await tester.pumpAndSettle();
        final page = tester.getRect(find.byKey(const ValueKey('home-empty')));
        final title = tester.getRect(find.text('还没有订阅'));
        final add = find.byKey(const ValueKey('home-empty-add'));
        expect(title.center.dx, closeTo(page.center.dx, 1));
        expect(tester.getRect(add).center.dx, closeTo(page.center.dx, 1));
        expect(tester.getRect(add).top, greaterThan(title.bottom));
        expect(find.descendant(of: add, matching: find.text('添加订阅')), findsOneWidget);
        expect(tester.getSemantics(add).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        // 说明里写了订阅从哪里来；按钮下面写了快捷键
        expect(find.textContaining('服务商'), findsOneWidget);
        expect(find.textContaining('Ctrl'), findsOneWidget);
        // 手机上的那一小块、状态带、列表都没有
        expect(find.byType(NoSubscriptionTile), findsNothing);
        expect(find.byKey(const ValueKey('home-band')), findsNothing);
        expect(find.byKey(status), findsNothing);
        expect(find.byKey(nodes), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('连着的时候订阅没了：主页仍是已连接的版式，看得见「已连接」和「断开」', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(900, 700);
        addTearDown(tester.view.reset);
        final rig = _Rig(profileId: 0)
          ..desktop = true
          ..nodesPane = const SizedBox.expand(key: ValueKey('nodes-stub'));
        addTearDown(rig.dispose);
        rig.vpn.push(_connected());
        await tester.pump();
        await tester.pumpWidget(rig.page());
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('home-empty')), findsNothing);
        expect(tester.widget<Text>(find.byKey(const ValueKey('home-state'))).data, '已连接');
        expect(find.byKey(const ValueKey('home-disconnect')), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('平板（触控）走同一个框架：不用这个版式（平板自己的版式见 home_page_tablet_test）', (tester) async {
      await open(tester, 800);
      expect(find.byKey(status), findsNothing);
      expect(find.byKey(nodes), findsNothing);
    });
  });

  group('展开的节点列表写延迟', () {
    setUp(() => latencyVerdicts.useScope(Object()));

    /// [tested]：测过的节点和它的延迟（0 是没有测通）。
    GroupState groups(Map<int, int> tested) => GroupState(
      groups: [
        ClientGroup(
          tag: 'proxy',
          type: OutboundType.selector,
          selectable: true,
          selected: 'node-0',
          isExpand: false,
          items: [
            for (var i = 0; i < 4; i++)
              ClientGroupItem(
                tag: 'node-$i',
                type: OutboundType.socks,
                urlTestTime: tested.containsKey(i) ? 1 : 0,
                urlTestDelay: tested[i] ?? 0,
              ),
          ],
        ),
      ],
      defaultGroup: 'proxy',
    );
    Finder inList(String text) => find.descendant(
      of: find.byType(HomeGroupPicker),
      matching: find.byWidgetPredicate((w) => w is Text && (w.data ?? w.textSpan?.toPlainText()) == text),
    );

    testWidgets('每一项写自己的延迟，没测过的写「--」；测速结果回来就更新；一项的高度不变', (tester) async {
      final semantics = tester.ensureSemantics();
      final rig = await open(tester, nodes: 4, groupState: groups({0: 48, 1: 230}));
      await tester.pumpAndSettle();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      expect(inList('48 ms'), findsWidgets);
      expect(inList('230 ms'), findsWidgets);
      expect(inList('--'), findsNWidgets(2));
      expect(find.bySemanticsLabel(RegExp(r'^node-1，延迟 230 毫秒')), findsOneWidget);
      expect(
        tester.getSize(find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(SlideGrid))).height,
        2 * HomeGroupPicker.itemHeight + Tiles.gap,
      );

      rig.group.push(groups({0: 48, 1: 90, 2: 510}));
      await tester.pumpAndSettle();
      expect(inList('90 ms'), findsWidgets);
      expect(inList('510 ms'), findsWidgets);
      expect(inList('230 ms'), findsNothing);
      semantics.dispose();
    });

    testWidgets('没选中的分组自己没有测速记录：写它落到的那个节点的延迟，和节点页一样', (tester) async {
      final inner = ClientGroup(
        tag: 'node-2',
        type: OutboundType.urltest,
        selectable: false,
        selected: 'inner',
        isExpand: false,
        items: [ClientGroupItem(tag: 'inner', type: OutboundType.socks, urlTestTime: 1, urlTestDelay: 77)],
      );
      // 派生状态里只有正在用的那条链上的组，没选中的分组要到内核给的全部组里找
      final state = groups({0: 48});
      final rig = await open(tester, nodes: 4, groupState: state);
      rig.vpn.push(rig.vpn.state.copyWith(groups: [...state.groups, inner]));
      await tester.pumpAndSettle();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      expect(inList('77 ms'), findsOneWidget);
      expect(inList('--'), findsNWidgets(2));
    });

    testWidgets('收着的时候测速结果才回来：点开就是新的数字', (tester) async {
      final rig = await open(tester, nodes: 4, groupState: groups({}));
      await tester.pumpAndSettle();
      rig.group.push(groups({0: 48, 1: 230}));
      await tester.pumpAndSettle();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      expect(inList('230 ms'), findsWidgets);
      expect(inList('--'), findsNWidgets(2));
    });

    testWidgets('测速测不通的写「超时」，内核留着的上一次的延迟不用', (tester) async {
      await open(tester, nodes: 4, groupState: groups({0: 48, 1: 230}));
      await tester.pumpAndSettle();
      latencyVerdicts.markNodeFailed('node-1', recordTime: 1);
      addTearDown(() => latencyVerdicts.useScope(Object()));
      await tester.pump();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      expect(inList('超时'), findsOneWidget);
      expect(inList('230 ms'), findsNothing);
    });

    /// 主页测速退回整组测速、没有结果：[measured] 是测的那一组。
    void groupTestExpired(String measured) {
      latencyVerdicts.markTested(homeLatencyKey(measured), now: DateTime.now().subtract(const Duration(minutes: 1)));
      addTearDown(() => latencyVerdicts.useScope(Object()));
    }

    testWidgets('主页整组测速没有结果，默认组选中的是节点：测的就是这一组，没有记录的每一项都写「超时」', (tester) async {
      await open(tester, nodes: 4, groupState: groups({1: 230}));
      await tester.pumpAndSettle();
      groupTestExpired('proxy');
      await tester.pump();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      expect(inList('超时'), findsNWidgets(3), reason: '选中的 node-0 和没选中的 node-2、node-3 都在测的那一组里');
      expect(inList('230 ms'), findsWidgets, reason: 'node-1 有这次的延迟');
      expect(inList('--'), findsNothing);
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('主页整组测速没有结果，默认组选中的是嵌套分组：只有选中的那一项写「超时」，没测到的仍写「--」', (tester) async {
      final semantics = tester.ensureSemantics();
      // proxy 选中 inner，inner 选中 auto，auto 落到 node-0；other 没选中，落到 node-1
      const members = {
        'proxy': ['inner', 'other', 'node-2'],
        'inner': ['auto'],
        'auto': ['node-0'],
        'other': ['node-1'],
      };
      final all = [
        for (final MapEntry(key: tag, value: items) in members.entries)
          ClientGroup(
            tag: tag,
            type: OutboundType.selector,
            selectable: true,
            selected: items.first,
            isExpand: false,
            items: [
              for (final item in items)
                ClientGroupItem(
                  tag: item,
                  type: members.containsKey(item) ? OutboundType.selector : OutboundType.socks,
                  urlTestTime: 0,
                  urlTestDelay: 0,
                ),
            ],
          ),
      ];
      final singBox = SingBox.fromJson({
        'dns': <String, dynamic>{},
        'inbounds': <dynamic>[],
        'route': <String, dynamic>{},
        'outbounds': [
          for (final MapEntry(key: tag, value: items) in members.entries)
            {'type': 'selector', 'tag': tag, 'outbounds': items},
          for (var i = 0; i < 3; i++) {'type': 'socks', 'tag': 'node-$i', 'server': '127.0.0.1', 'server_port': 1},
        ],
      });
      final rig = await open(
        tester,
        entry: SubscriptionItemEntry(singBox: singBox, syncStatus: SyncStatus.success),
        groupState: GroupState(groups: all.take(3).toList(), defaultGroup: 'proxy'),
      );
      rig.vpn.push(rig.vpn.state.copyWith(groups: all));
      await tester.pumpAndSettle();
      expect(rig.proxies.getSelectedGroup(), 'auto', reason: '前提：主页测速测的是最里面的那一组');
      groupTestExpired('auto');
      await tester.pump();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();

      String spoken(String tag) =>
          tester.getSemantics(find.descendant(of: find.byType(HomeGroupPicker), matching: find.bySemanticsLabel(RegExp('^$tag')))).label;
      expect(spoken('inner'), contains('超时'), reason: '选中的嵌套分组没有写主页整组测速的「超时」');
      expect(spoken('other'), isNot(contains('超时')), reason: '没选中的分组没有测到');
      expect(spoken('node-2'), isNot(contains('超时')), reason: '没选中的节点没有测到');
      expect(inList('超时'), findsOneWidget);
      expect(inList('--'), findsNWidgets(2));
      semantics.dispose();
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('断开、收起的那一小段时间里：数字留着，不先变成「--」', (tester) async {
      final rig = await open(tester, nodes: 4, groupState: groups({0: 48, 1: 230}));
      await tester.pumpAndSettle();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      rig.group.push(const GroupState());
      rig.vpn.push(rig.vpn.state.copyWith(proxyState: const ProxyStopped()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(inList('230 ms'), findsWidgets, reason: '前提：还在收起');
      expect(inList('--'), findsNWidgets(2));
      await tester.pumpAndSettle();
      expect(find.byType(HomeGroupPicker), findsNothing);
    });

    testWidgets('2 倍字号、360 宽：放得下', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, nodes: 4, groupState: groups({0: 48, 1: 1230}));
      await tester.pumpAndSettle();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(inList('1230 ms'), findsWidgets);
    });
  });

  group('代理组开合时页面跟着走', () {
    testWidgets('内容比屏幕矮、展开后超出：每一帧出站模式一排都在悬浮栏上方，页面贴着底；收起后回到原位', (tester) async {
      await open(tester);
      await tester.pumpAndSettle();
      expect(groupTile, findsOneWidget);
      expect(modes, findsOneWidget);
      // 前提：收起时不用滚
      expect(pageScroll(tester).maxScrollExtent, 0);
      expect(tester.getRect(modes).bottom, lessThan(floor(tester)));

      void check() {
        final position = pageScroll(tester);
        expect(tester.getRect(modes).bottom, lessThanOrEqualTo(floor(tester) + 1), reason: '出站模式被挤到悬浮栏后面了');
        expect(position.pixels, closeTo(position.maxScrollExtent, 0.5), reason: '页面没有贴着底');
      }

      // 展开
      await tester.tap(groupTile);
      await tester.pump();
      await frames(tester, each: check);
      await tester.pumpAndSettle();
      check();
      // 前提：展开后确实超出了屏幕（否则这条测试什么都没测到）
      expect(pageScroll(tester).maxScrollExtent, greaterThan(0));
      expect(find.byType(HomeGroupPicker), findsOneWidget);
      // 出站模式停在悬浮栏正上方，不多出空白
      expect(tester.getRect(modes).bottom, closeTo(floor(tester), 1));

      // 收起
      await tester.tap(groupTile);
      await tester.pump();
      await frames(tester, each: check);
      await tester.pumpAndSettle();
      expect(pageScroll(tester).maxScrollExtent, 0);
      expect(pageScroll(tester).pixels, 0);
    });

    testWidgets('展开后页面停在一行的边上：最上面露出来的那一行是整行，不会被切掉一截', (tester) async {
      await open(tester);
      await tester.pumpAndSettle();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      expect(pageScroll(tester).pixels, greaterThan(0), reason: '前提：展开后页面往上走了');
      final top = tester.getRect(find.byType(SingleChildScrollView).first).top;
      for (final key in ['home-header', 'home-strip', 'home-subscription', 'node-tile']) {
        final rect = tester.getRect(find.byKey(ValueKey(key)));
        // 滚出去了（最多剩下面 12 的空白边）；或者整行都在
        final hidden = rect.bottom <= top + 12.5;
        final whole = rect.top >= top - 0.5;
        expect(hidden || whole, isTrue, reason: '$key 被切掉了一截：$rect，可见范围从 $top 起');
      }
      // 出站模式仍然停在悬浮栏正上方
      expect(tester.getRect(modes).bottom, closeTo(floor(tester), 1));
    });

    for (final height in [600.0, 620.0, 640.0, 660.0, 680.0, 700.0, 720.0, 760.0, 820.0, 900.0]) {
      testWidgets('展开区尽量多露（屏幕高 $height）：页面往上让到当前节点那一块顶着上边，展开区至少露出四行', (tester) async {
        await open(tester, height: height);
        await tester.pumpAndSettle();
        await tester.tap(groupTile);
        await tester.pumpAndSettle();
        // 展开区里那一列表露出来多高（上面有一道 4 的缝）
        final shown = tester.getSize(find.byType(HomeGroupPicker)).height - 4;
        const fourRows = 52 * 4 + 4 * 3;
        expect(shown, greaterThanOrEqualTo(fourRows - 0.5), reason: '只露出 $shown');
        // 最多六行半：最后半行告诉人下面还有
        expect(shown, lessThanOrEqualTo(52 * 6.5 + 4 * 6 + 0.5));
        // 当前节点和代理组那一行都还在屏幕里
        final top = tester.getRect(find.byType(SingleChildScrollView).first).top;
        expect(tester.getRect(find.byKey(const ValueKey('node-tile'))).top, greaterThanOrEqualTo(top - 0.5));
        expect(tester.getRect(modes).bottom, lessThanOrEqualTo(floor(tester) + 1));
      });
    }

    /// 最上面露出来的那一块是整块（或者整块滚出去了），代理组一行还在屏幕里。
    void expectWholeRows(WidgetTester tester, String why) {
      final top = tester.getRect(find.byType(SingleChildScrollView).first).top;
      for (final key in ['home-header', 'home-strip', 'home-subscription', 'node-tile']) {
        final rect = tester.getRect(find.byKey(ValueKey(key)));
        final hidden = rect.bottom <= top + 12.5;
        final whole = rect.top >= top - 0.5;
        expect(hidden || whole, isTrue, reason: '$why：$key 被切掉了一截：$rect，可见范围从 $top 起');
      }
      expect(tester.getRect(groupTile).top, greaterThanOrEqualTo(top - 0.5), reason: '$why：代理组一行被滚出去了');
      expect(tester.getRect(modes).bottom, lessThanOrEqualTo(floor(tester) + 1), reason: why);
    }

    testWidgets('组不多（四行）时也停在一行的边上：裁掉的是列表实际的高度，不是上限', (tester) async {
      for (var height = 480.0; height <= 800; height += 10) {
        await open(tester, height: height, nodes: 8);
        await tester.pumpAndSettle();
        await tester.tap(groupTile);
        await tester.pumpAndSettle();
        expectWholeRows(tester, '屏幕高 $height');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('很矮的屏幕：展开后代理组这一行仍在屏幕里，列表有多少地方用多少', (tester) async {
      for (var height = 250.0; height <= 600; height += 5) {
        await open(tester, height: height, nodes: 47);
        await tester.pumpAndSettle();
        // 收起时内容就比屏幕高：先把代理组一行滚进来
        await tester.ensureVisible(groupTile);
        await tester.pumpAndSettle();
        await tester.tap(groupTile);
        await tester.pumpAndSettle();
        final top = tester.getRect(find.byType(SingleChildScrollView).first).top;
        expect(tester.getRect(groupTile).top, greaterThanOrEqualTo(top - 0.5), reason: '屏幕高 $height：代理组一行被滚出去了');
        expect(tester.getRect(modes).bottom, lessThanOrEqualTo(floor(tester) + 1), reason: '屏幕高 $height');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('只有一行的组：放得下就整行露出来，不多裁；放不下时代理组这一行顶着上边', (tester) async {
      for (var height = 250.0; height <= 700; height += 5) {
        await open(tester, height: height, nodes: 2);
        await tester.pumpAndSettle();
        await tester.ensureVisible(groupTile);
        await tester.pumpAndSettle();
        await tester.tap(groupTile);
        await tester.pumpAndSettle();
        final top = tester.getRect(find.byType(SingleChildScrollView).first).top;
        final tileTop = tester.getRect(groupTile).top;
        final shown = tester.getSize(find.byType(HomeGroupPicker)).height - 4;
        expect(tileTop, greaterThanOrEqualTo(top - 0.5), reason: '屏幕高 $height：代理组一行被滚出去了');
        if (shown < 52 - 0.5) {
          expect(tileTop, lessThanOrEqualTo(top + 4.5), reason: '屏幕高 $height：列表只露出 $shown，页面却没有让到头');
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('展开着的时候把系统字号调小：不报错，展开区至少还有一行', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, height: 560, nodes: 47);
      await tester.pumpAndSettle();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      // 前提：1.6 倍时裁掉的比 1.0 倍的整张列表（六行半 362）还多，否则这条测试没测到东西
      final shownBig = tester.getSize(find.byType(HomeGroupPicker)).height - 4;
      expect((52 * 1.6 * 6.5 + 4 * 6) - shownBig, greaterThan(362 - 52));
      tester.platformDispatcher.textScaleFactorTestValue = 1.0;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(HomeGroupPicker)).height - 4, greaterThanOrEqualTo(52 - 0.5));
    });

    testWidgets('大字号（1.6 倍）、屏幕够高：第七行露出半行', (tester) async {
      await open(tester, height: 1400);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      final shown = tester.getSize(find.byType(HomeGroupPicker)).height - 4;
      const row = 52 * 1.6;
      expect(shown, closeTo(row * 6.5 + 4 * 6, 1));
    });

    testWidgets('屏幕够高时露出六行半，不再多', (tester) async {
      await open(tester, height: 1000);
      await tester.pumpAndSettle();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      final shown = tester.getSize(find.byType(HomeGroupPicker)).height - 4;
      expect(shown, greaterThan(52 * 6));
      expect(shown, lessThanOrEqualTo(52 * 6.5 + 4 * 6 + 0.5));
    });

    testWidgets(
      '展开是一个连贯的动作：出站模式开始往下走的同时，页面就开始往上走（不是先推到底、再轮到页面动）',
      (tester) async {
        await open(tester);
        await tester.pumpAndSettle();
        final modesStart = tester.getRect(modes).bottom;
        await tester.tap(groupTile);
        await tester.pump();
        int? modesMovedAt, pageMovedAt;
        var frame = 0;
        await frames(
          tester,
          each: () {
            frame++;
            if (modesMovedAt == null && tester.getRect(modes).bottom - modesStart > 0.5) modesMovedAt = frame;
            if (pageMovedAt == null && pageScroll(tester).pixels > 0.5) pageMovedAt = frame;
          },
        );
        await tester.pumpAndSettle();
        expect(pageScroll(tester).maxScrollExtent, greaterThan(0), reason: '前提：展开后超出屏幕');
        expect(modesMovedAt, isNotNull);
        expect(pageMovedAt, isNotNull);
        expect(pageMovedAt! - modesMovedAt!, lessThanOrEqualTo(1), reason: '页面第 $pageMovedAt 帧才动，出站模式第 $modesMovedAt 帧就动了');
      },
    );
    // ↑ 这一条曾经失败：滚动区在 Scaffold 的 body 里拿到的是松约束，内容比屏幕矮时它只有内容那么高，
    // 展开的前一段是滚动区在长高、之后页面才滚。现在滚动区始终撑满可用的高度。

    testWidgets('收起到一半再点开：页面的位置连续，不跳', (tester) async {
      // 屏幕矮一些：页面要滚的距离长，收起的中途好停
      await open(tester, height: 540);
      await tester.pumpAndSettle();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      expect(pageScroll(tester).maxScrollExtent, greaterThan(0));

      // 收起，走到一半
      await tester.tap(groupTile);
      await tester.pump();
      final start = pageScroll(tester).pixels;
      final closing = <double>[start];
      while (closing.last > start * 0.7 && closing.length < 14) {
        closing.addAll(await frames(tester, count: 1));
      }
      expect(closing.last, lessThan(closing.first), reason: '前提：收起已经在走');
      expect(closing.last, greaterThan(0), reason: '前提：还没收完');

      // 再点开
      await tester.tap(groupTile);
      await tester.pump();
      final reopening = await frames(tester, count: 40);
      // 收起本来就走得快（一帧几十），所以不拿固定的数来卡：折回的那一步，不该比收起途中
      // 最大的一步还大——跳变会是一大步
      var natural = 0.0;
      for (var i = 1; i < closing.length; i++) {
        natural = natural < (closing[i] - closing[i - 1]).abs() ? (closing[i] - closing[i - 1]).abs() : natural;
      }
      final turn = (reopening.first - closing.last).abs();
      expect(turn, lessThanOrEqualTo(natural + 1), reason: '折回的那一帧跳了：${closing.last} → ${reopening.first}');
      // 之后一路往回走，没有哪一帧倒着跳
      for (var i = 1; i < reopening.length; i++) {
        expect(reopening[i], greaterThanOrEqualTo(reopening[i - 1] - 0.5), reason: '第 $i 帧往回跳了');
      }
      await tester.pumpAndSettle();
      final position = pageScroll(tester);
      expect(position.pixels, closeTo(position.maxScrollExtent, 0.5));
      expect(tester.getRect(modes).bottom, closeTo(floor(tester), 1));
    });

    testWidgets('展开着的时候断开连接：展开区收起并撤掉，页面不留多出来的可滚动空白', (tester) async {
      final rig = await open(tester);
      await tester.pumpAndSettle();
      await tester.tap(groupTile);
      await tester.pumpAndSettle();
      expect(pageScroll(tester).maxScrollExtent, greaterThan(0));
      expect(find.text('node-3'), findsWidgets);

      rig.vpn.push(const VpnState(proxyState: ProxyStopped()));
      await tester.pumpAndSettle();
      expect(find.text('node-3'), findsNothing);
      expect(groupTile, findsNothing);
      expect(pageScroll(tester).maxScrollExtent, 0);
      expect(pageScroll(tester).pixels, 0);
    });
  });

  group('主页的节点块和旁边几样东西', () {
    testWidgets('怎么连那句话不在节点块里（节点块能点，那句话只是说明）；节点块的读屏名称里也没有它', (tester) async {
      // 这句话写在主框架的底板上（PowerHint，test/ui/main/power_hint_test.dart）
      SettingsStorage.instance.rememberLast(profileId: 1, node: 'node-1', group: 'proxy', mode: 'rule');
      await open(tester, connected: false);
      await tester.pumpAndSettle();
      final l10n = S.of(tester.element(find.byType(HomePageMobile)));
      final tile = find.byKey(const ValueKey('node-tile'));
      expect(tile, findsOneWidget);
      expect(find.text(l10n.tapPowerHint), findsNothing);
      expect(tester.getSemantics(tile).label, isNot(contains(l10n.tapPowerHint)));
      expect(tester.getSemantics(tile).label, contains(l10n.willUse));
    });

    testWidgets('从没连过（没有上次用过的节点）：未连接、连接中都没有节点块，订阅块自己是完整的一块', (tester) async {
      final rig = await open(tester, connected: false);
      await tester.pumpAndSettle();
      final tile = find.byKey(const ValueKey('node-tile'));
      expect(tile, findsNothing);
      // 下面没有紧跟着的块：订阅块的下边是大圆角
      Tile sub() => tester.widget<Tile>(find.byKey(const ValueKey('subscription-tile')));
      expect(sub().radius.bottomLeft, const Radius.circular(Tiles.outer));

      rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tile, findsNothing);
      expect(sub().radius.bottomLeft, const Radius.circular(Tiles.outer));
    });

    testWidgets('当前订阅更新失败：主页订阅块读给读屏的一句话里带原因（看得见的那行字不进读屏）', (tester) async {
      await open(
        tester,
        entry: SubscriptionItemEntry(
          profile: const ProfileEntry(id: 1, userOrder: 0, name: '订阅A', url: 'https://example.com/sub'),
          singBox: _fixture(),
          syncStatus: SyncStatus.error,
          failure: SyncFailure.timeout,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getSemantics(find.byKey(const ValueKey('subscription-tile'))).label, contains('更新失败：超时'));
    });

    testWidgets('测速块带「测速」两个字，这一行不因此变高', (tester) async {
      await open(tester);
      await tester.pumpAndSettle();
      final l10n = S.of(tester.element(find.byType(HomePageMobile)));
      final tile = find.byKey(const ValueKey('test-tile'));
      expect(find.descendant(of: tile, matching: find.text(l10n.speedTestShort)), findsOneWidget);
      // 这一行的高度由代理组那一块自己定（两行字加内边距，测试字体下是 55）。测速块加了字以后
      // 仍是这个数：和绝对值比，不和旁边那一块比（两块等高是布局保证的，比不出变没变高）
      expect(tester.getSize(groupTile).height, closeTo(55, 0.5));
      expect(tester.getSize(tile).height, closeTo(55, 0.5));
      expect(tester.getSize(tile).width, 64);
    });
  });

  group('出口 IP 胶囊', () {
    final chip = find.byKey(const ValueKey('exit-ip-chip'));

    List<String> captureAnnouncements(WidgetTester tester) {
      final said = <String>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (
        message,
      ) async {
        final m = message as Map<dynamic, dynamic>;
        if (m['type'] == 'announce') said.add((m['data'] as Map<dynamic, dynamic>)['message'] as String);
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, null),
      );
      return said;
    }

    // 地址的任何一段、国旗，都不该出现
    final leaks = RegExp('203|113|🇹🇭');

    testWidgets('电脑上：读屏的「复制地址」挂在胶囊自己身上', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final handle = tester.ensureSemantics();
        await open(tester, connected: false);
        await tester.pumpAndSettle();
        expectMenuActionOnRow(tester, chip, '复制地址');
        handle.dispose();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('点一下遮蔽：屏幕上和读屏里都没有地址和国旗，选择记下来，播报一次；再点恢复', (tester) async {
      final handle = tester.ensureSemantics();
      final said = captureAnnouncements(tester);
      await open(tester, connected: false);
      await tester.pumpAndSettle();
      final l10n = S.of(tester.element(find.byType(HomePageMobile)));
      expect(find.textContaining('203.0.113.7'), findsOneWidget);
      expect(find.textContaining('🇹🇭'), findsOneWidget);
      expect(SettingsStorage().hideExitIp, isFalse);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(find.textContaining(leaks), findsNothing);
      expect(find.bySemanticsLabel(leaks), findsNothing);
      expect(find.descendant(of: chip, matching: find.text(l10n.exitIpHidden)), findsOneWidget);
      expect(SettingsStorage().hideExitIp, isTrue);
      expect(said, [l10n.a11yExitIpHidden]);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(find.textContaining('203.0.113.7'), findsOneWidget);
      expect(find.textContaining('🇹🇭'), findsOneWidget);
      expect(SettingsStorage().hideExitIp, isFalse);
      expect(said, [l10n.a11yExitIpHidden, l10n.a11yExitIpShown]);
      handle.dispose();
    });

    testWidgets('查不到：写「未取到」，刷新键停下', (tester) async {
      await open(tester, connected: false, ipLoader: () async => throw StateError('blocked'));
      await tester.pumpAndSettle();
      final l10n = S.of(tester.element(find.byType(HomePageMobile)));
      expect(l10n.ipUnavailable, '未取到');
      expect(find.descendant(of: chip, matching: find.text(l10n.ipUnavailable)), findsOneWidget);
      // 能走到这里说明 pumpAndSettle 等到了：刷新键没有一直转
    });

    testWidgets('加载中、之前拿到过地址：继续写上一次的地址，不换成「…」', (tester) async {
      final rig = await open(tester, connected: false);
      await tester.pumpAndSettle();
      expect(find.textContaining('203.0.113.7'), findsOneWidget);

      // 这一次一直不回来
      final hung = Completer<IpModel?>();
      rig.ipLoader = () => hung.future;
      unawaited(rig.connect.refresh());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(rig.connect.state.isLoading, isTrue);
      expect(find.descendant(of: chip, matching: find.textContaining('203.0.113.7')), findsOneWidget);
      expect(find.text('…'), findsNothing);

      // 收尾：让转圈停下，测试结束时不留在跑的动画
      hung.complete(IpModel(ip: '203.0.113.7', version: IpVersion.ipv4, countryCode: 'TH'));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('代理组那一行的小字写这个选择器在订阅里的名字（和节点页第一个标签一样），不写笼统的「代理组」', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    final l10n = S.of(tester.element(find.byType(HomePageMobile)));
    // 订阅里这个选择器叫 proxy，里面 14 个节点
    expect(groupNameWithCount(l10n, 'proxy', nodes: 14, total: 15), 'proxy · 14 个节点');
    expect(groupNameWithCount(l10n, 'proxy', nodes: 0, total: 3), 'proxy · 3 项', reason: '里面全是代理组');
    // 画面上是名字和「 · 14 个节点」两段挨着（名字太长时只截名字）；读屏读成一句
    final name = find.descendant(of: groupTile, matching: find.byKey(const ValueKey('proxy-group-name')));
    final count = find.descendant(of: groupTile, matching: find.byKey(const ValueKey('proxy-group-count')));
    expect(tester.widget<Text>(name).data! + tester.widget<Text>(count).data!, 'proxy · 14 个节点');
    expect(tester.getTopLeft(count).dx, closeTo(tester.getTopRight(name).dx, 0.01));
    expect(find.bySemanticsLabel(RegExp('proxy · 14 个节点')), findsOneWidget);
    expect(find.textContaining('代理组'), findsNothing);
  });

  testWidgets('代理组的名字很长：截断的是名字，「· N 个节点」留在后面看得见', (tester) async {
    final long = '🇭🇰 香港 IEPL 专线 · 流媒体解锁 · 自动选择最快的节点 · 备用线路 ${'很长' * 20}';
    await open(tester, groupTag: long);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final name = find.descendant(of: groupTile, matching: find.byKey(const ValueKey('proxy-group-name')));
    final count = find.descendant(of: groupTile, matching: find.byKey(const ValueKey('proxy-group-count')));
    expect(tester.widget<Text>(count).data, ' · 14 个节点');
    // 「· 14 个节点」完整地在这一块里面，没有被名字挤出去
    final tile = tester.getRect(groupTile);
    final countRect = tester.getRect(count);
    expect(countRect.width, greaterThan(30));
    expect(countRect.right, lessThanOrEqualTo(tile.right));
    // 名字被截断了：它占的宽度比不限宽时短
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: name, matching: find.byType(RichText)),
    );
    expect(paragraph.didExceedMaxLines || paragraph.size.width < paragraph.getMaxIntrinsicWidth(double.infinity), isTrue);
  });

  testWidgets('断开时收起的那一小段：代理组和出站模式还画着，但已经点不到、读屏和键盘也到不了', (tester) async {
    final rig = await open(tester, connected: true);
    await tester.pumpAndSettle();
    IgnorePointer guard() => tester.widget<IgnorePointer>(find.byKey(const ValueKey('unfold-guard')));
    expect(guard().ignoring, isFalse);

    rig.vpn.push(const VpnState(proxyState: ProxyStopping()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // 还在收起的动画里：画面还在
    expect(find.byKey(const ValueKey('group-tile')), findsOneWidget);
    expect(guard().ignoring, isTrue);
    expect(tester.getSemantics(find.byKey(const ValueKey('unfold-guard'))).label, isEmpty);
    await tester.pumpAndSettle();
  });

  testWidgets('节点没换、只换了出站模式：记下来的「上次使用」跟着换（断开后写的是最后用的那个模式）', (tester) async {
    final rig = await open(tester, connected: true);
    await tester.pumpAndSettle();
    expect(rig.proxies.state.selectedGroupItem?.tag, 'node-0', reason: '前提：有当前节点');
    rig.vpn.push(
      rig.vpn.state.copyWith(
        clashMode: ClientClashMode(modes: const ['Rule', 'direct', 'global'], currentMode: ClashMode.global),
      ),
    );
    await tester.pumpAndSettle();
    expect(rig.proxies.state.selectedGroupItem?.tag, 'node-0', reason: '前提：节点没换');
    expect(SettingsStorage.instance.lastUsedFor(1)?.mode, ClashMode.global);
  });

  test('这个订阅还没有记过节点时先用了直连：也记得住，写出来只有模式、没有节点', () {
    SettingsStorage.mockInit();
    final storage = SettingsStorage.instance;
    expect(storage.lastUsedFor(1), isNull);
    storage.rememberLastMode(profileId: 1, mode: ClashMode.direct);
    expect(storage.lastUsedFor(1)?.mode, ClashMode.direct);
    expect(storage.lastUsedFor(1)?.node, isNull);
    // 记着别的订阅的节点时：换成这个订阅的直连，不带着别人的节点
    storage.rememberLast(profileId: 2, node: 'node-x', group: 'g', mode: 'Rule');
    storage.rememberLastMode(profileId: 1, mode: ClashMode.direct);
    expect(storage.lastUsedFor(2), isNull);
    expect(storage.lastUsedFor(1)?.node, isNull);
    // 同一个订阅：节点和代理组留着，只换模式
    storage.rememberLast(profileId: 1, node: 'node-0', group: 'proxy', mode: 'Rule');
    storage.rememberLastMode(profileId: 1, mode: ClashMode.direct);
    expect(storage.lastUsedFor(1), (node: 'node-0', group: 'proxy', mode: ClashMode.direct));
  });

  /// 换节点以后等 1 秒再取出口 IP：等过这段时间。
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  testWidgets('连接中换了节点：重新获取出口 IP（在测不通的节点上取失败以后，换回能通的节点不再停在失败）', (tester) async {
    var fail = true;
    final rig = await open(
      tester,
      ipLoader: () async => fail ? throw Exception('unreachable') : IpModel(ip: '203.0.113.9', version: IpVersion.ipv4),
    );
    await tester.pumpAndSettle();
    final calls = rig.ipCalls;
    expect(rig.connect.state.error, isNotNull, reason: '前提：在当前节点上取失败了');
    fail = false;
    final next = ClientGroupItem(tag: 'node-1', type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0);
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    rig.proxies.emit(rig.proxies.state.copyWith(selectedGroupItem: next));
    await tester.pump();
    expect(rig.connect.state.isLoading, isTrue, reason: '换了节点，上一个节点的结果还留着');
    await settle(tester);
    expect(rig.ipCalls, calls + 1);
    expect(rig.connect.state.ipInfo?.ip, '203.0.113.9');
    // 只是延迟数字更新、节点没换：不再取
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    rig.proxies.emit(rig.proxies.state.copyWith(selectedGroupItem: next.copyWith(urlTestTime: 1, urlTestDelay: 80)));
    await settle(tester);
    expect(rig.ipCalls, calls + 1);
  });

  testWidgets('连接中短时间里换了几次节点（测速时自动选择组会这样）：停下以后只取一次', (tester) async {
    final rig = await open(tester);
    await tester.pumpAndSettle();
    final calls = rig.ipCalls;
    for (final tag in ['node-1', 'node-2', 'node-3']) {
      final node = ClientGroupItem(tag: tag, type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0);
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      rig.proxies.emit(rig.proxies.state.copyWith(selectedGroupItem: node));
      await tester.pump(const Duration(milliseconds: 300));
    }
    await settle(tester);
    expect(rig.ipCalls, calls + 1);
  });

  testWidgets('界面看不见时换了节点：不取，回到前台再取一次', (tester) async {
    final rig = await open(tester);
    await tester.pumpAndSettle();
    addTearDown(() {
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
    });
    final calls = rig.ipCalls;
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    for (final tag in ['node-1', 'node-2']) {
      final node = ClientGroupItem(tag: tag, type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0);
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      rig.proxies.emit(rig.proxies.state.copyWith(selectedGroupItem: node));
      await tester.pump(const Duration(seconds: 2));
    }
    expect(rig.ipCalls, calls, reason: '界面看不见时去查了出口 IP');
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester);
    expect(rig.ipCalls, calls + 1);
    // 再切走、切回，节点没换：不取
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester);
    expect(rig.ipCalls, calls + 1);
  });

  group('界面看不见时换了节点，随后断开或重连：出口 IP 只取那一次', () {
    void lifecycle(WidgetTester tester, List<AppLifecycleState> states) {
      for (final s in states) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
    }

    void hide(WidgetTester tester) => lifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.hidden]);

    Future<void> show(WidgetTester tester) async {
      lifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    }

    Future<void> change(WidgetTester tester, _Rig rig, String tag) async {
      final node = ClientGroupItem(tag: tag, type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0);
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      rig.proxies.emit(rig.proxies.state.copyWith(selectedGroupItem: node));
      await tester.pump(const Duration(seconds: 2));
    }

    Future<void> push(WidgetTester tester, _Rig rig, ProxyState state) async {
      rig.vpn.push(_connected().copyWith(proxyState: state));
      await tester.pump(const Duration(seconds: 2));
    }

    Future<_Rig> openHidden(WidgetTester tester) async {
      final rig = await open(tester);
      await tester.pumpAndSettle();
      addTearDown(
        () => lifecycle(tester, [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]),
      );
      hide(tester);
      return rig;
    }

    testWidgets('断开：回到前台不再取', (tester) async {
      final rig = await openHidden(tester);
      final calls = rig.ipCalls;
      await change(tester, rig, 'node-1');
      expect(rig.ipCalls, calls, reason: '前提：界面看不见时换节点不取');
      await push(tester, rig, const ProxyStopped());
      expect(rig.ipCalls, calls + 1, reason: '前提：断开时立刻取一次');
      await show(tester);
      expect(rig.ipCalls, calls + 1, reason: '断开时已经取过出口 IP，回到前台又取了一次');
    });

    testWidgets('重连：回到前台不再取', (tester) async {
      final rig = await openHidden(tester);
      final calls = rig.ipCalls;
      await change(tester, rig, 'node-1');
      await push(tester, rig, const ProxyStopping());
      await push(tester, rig, const ProxyStarting());
      expect(rig.ipCalls, calls, reason: '前提：还没连上时不取');
      await push(tester, rig, const ProxyStarted());
      expect(rig.ipCalls, calls + 1, reason: '前提：连上时立刻取一次');
      await show(tester);
      expect(rig.ipCalls, calls + 1, reason: '连上时已经取过出口 IP，回到前台又取了一次');
    });

    testWidgets('重连以后又换了节点：回到前台仍取一次', (tester) async {
      final rig = await openHidden(tester);
      await change(tester, rig, 'node-1');
      await push(tester, rig, const ProxyStopped());
      await push(tester, rig, const ProxyStarted());
      final calls = rig.ipCalls;
      await change(tester, rig, 'node-2');
      expect(rig.ipCalls, calls, reason: '前提：界面看不见时换节点不取');
      await show(tester);
      expect(rig.ipCalls, calls + 1, reason: '重连以后换的节点，回到前台没有取出口 IP');
    });
  });

  group('连接中当前节点经过「没有节点」换了：出口 IP', () {
    HomeProxiesState withNode(HomeProxiesState s, ClientGroupItem? node) => HomeProxiesState(
      defaultGroup: s.defaultGroup,
      selectedGroupItem: node,
      outboundGroups: s.outboundGroups,
      allOutbounds: s.allOutbounds,
      groupMembers: s.groupMembers,
    );
    ClientGroupItem node(String tag) => ClientGroupItem(tag: tag, type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0);

    testWidgets('node-0 → 没有节点 → node-1：重新获取一次出口 IP', (tester) async {
      final rig = await open(tester);
      await tester.pumpAndSettle();
      expect(rig.proxies.state.selectedGroupItem?.tag, 'node-0', reason: '前提：当前节点是 node-0');
      final calls = rig.ipCalls;
      final base = rig.proxies.state;
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      rig.proxies.emit(withNode(base, null));
      await tester.pumpAndSettle();
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      rig.proxies.emit(withNode(base, node('node-1')));
      await settle(tester);
      expect(rig.ipCalls, calls + 1, reason: '经过「没有节点」换成别的节点以后没有重新获取出口 IP');
    });

    testWidgets('node-0 → 没有节点 → node-0：节点没换，不取', (tester) async {
      final rig = await open(tester);
      await tester.pumpAndSettle();
      final calls = rig.ipCalls;
      final base = rig.proxies.state;
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      rig.proxies.emit(withNode(base, null));
      await tester.pumpAndSettle();
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      rig.proxies.emit(withNode(base, node('node-0')));
      await settle(tester);
      expect(rig.ipCalls, calls);
    });

    testWidgets('断开再连上：连上后第一次出现的节点不和上一条连接的节点比，只由连上那一下取', (tester) async {
      final rig = await open(tester);
      await tester.pumpAndSettle();
      // 这一条连接最后用的是 node-1；重新连上后内核报的是 node-0
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      rig.proxies.emit(withNode(rig.proxies.state, node('node-1')));
      await settle(tester);
      final calls = rig.ipCalls;
      rig.vpn.push(rig.vpn.state.copyWith(proxyState: const ProxyStopped()));
      await tester.pumpAndSettle();
      expect(rig.ipCalls, calls + 1, reason: '前提：断开时取一次');
      rig.vpn.push(_connected());
      await tester.pumpAndSettle();
      expect(rig.proxies.state.selectedGroupItem?.tag, 'node-0', reason: '前提：连上后当前节点是 node-0');
      await settle(tester);
      expect(rig.ipCalls, calls + 2);
    });
  });

  group('连接中切换出站模式：出口 IP', () {
    ClientClashMode mode(String current) =>
        ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: current);

    testWidgets('切到直连、再切回规则：各重新获取一次', (tester) async {
      final rig = await open(tester);
      await tester.pumpAndSettle();
      expect(rig.proxies.state.selectedGroupItem?.tag, 'node-0', reason: '前提：当前节点是 node-0');
      final calls = rig.ipCalls;
      rig.vpn.push(rig.vpn.state.copyWith(clashMode: mode('Direct')));
      await settle(tester);
      expect(rig.proxies.state.selectedGroupItem, isNull, reason: '前提：直连时没有当前节点');
      expect(rig.ipCalls, calls + 1, reason: '切到直连以后没有重新获取出口 IP');
      rig.vpn.push(rig.vpn.state.copyWith(clashMode: mode('Rule')));
      await settle(tester);
      expect(rig.proxies.state.selectedGroupItem?.tag, 'node-0', reason: '前提：切回来还是原来的节点');
      expect(rig.ipCalls, calls + 2, reason: '从直连切回规则以后没有重新获取出口 IP');
    });

    testWidgets('刚连上，第一次收到模式：不取，只由连上那一下取', (tester) async {
      final rig = await open(tester, connected: false);
      await tester.pumpAndSettle();
      final calls = rig.ipCalls;
      rig.vpn.push(const VpnState(proxyState: ProxyStarted()));
      await settle(tester);
      expect(rig.vpn.state.clashMode, isNull, reason: '前提：还没收到模式');
      expect(rig.ipCalls, calls + 1, reason: '前提：连上时取一次');
      rig.vpn.push(rig.vpn.state.copyWith(clashMode: mode('Rule')));
      await settle(tester);
      expect(rig.ipCalls, calls + 1, reason: '第一次收到模式时又取了一次出口 IP');
    });

    testWidgets('模式和节点一起换：只取一次', (tester) async {
      final rig = await open(tester);
      await tester.pumpAndSettle();
      final calls = rig.ipCalls;
      rig.vpn.push(rig.vpn.state.copyWith(clashMode: mode(ClashMode.global)));
      await tester.pump();
      final node = ClientGroupItem(tag: 'node-1', type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0);
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      rig.proxies.emit(rig.proxies.state.copyWith(selectedGroupItem: node));
      await settle(tester);
      expect(rig.ipCalls, calls + 1);
    });
  });

  group('测速按钮和整组估算', () {
    // 主页的测速结论按这个键记（见 home_page_mobile.dart 的 homeLatencyKey）
    const key = '@home/proxy';

    testWidgets('点了测速、还没退回整组测速：不登记整组估算；退回整组测速时才登记', (tester) async {
      final rig = await open(tester);
      await tester.pumpAndSettle();
      addTearDown(() => latencyVerdicts.useScope(Object()));
      await tester.tap(find.byKey(const ValueKey('test-tile')));
      await tester.pump();
      expect(rig.group.tests, 1, reason: '前提：发起了测速');
      final later = DateTime.now().add(const Duration(minutes: 1));
      expect(
        latencyVerdicts.timedOut(key, urlTestTime: 0, now: later),
        isFalse,
        reason: '点击时就登记了整组估算（逐个测速还在进行，没有整组测速）',
      );
      rig.group.onFallback?.call();
      expect(latencyVerdicts.timedOut(key, urlTestTime: 0, now: later), isTrue, reason: '退回整组测速时没有登记整组估算');
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('逐个测速全部测成（没有退回整组测速）：节点的「超时」到期以后，不会被整组估算再写回「超时」', (tester) async {
      final rig = await open(tester);
      await tester.pumpAndSettle();
      addTearDown(() => latencyVerdicts.useScope(Object()));
      await tester.tap(find.byKey(const ValueKey('test-tile')));
      await tester.pump();
      expect(rig.group.tests, 1, reason: '前提：发起了测速');
      latencyVerdicts.markNodeFailed('node-0');
      final expired = DateTime.now().add(LatencyVerdicts.keep + const Duration(seconds: 1));
      expect(
        latencyVerdicts.timedOut(key, urlTestTime: 0, node: 'node-0', now: expired),
        isFalse,
        reason: '没有整组测速，整组估算却把到期的节点写回了「超时」',
      );
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('再点一次测速：上一次的「超时」马上不算数', (tester) async {
      await open(tester);
      await tester.pumpAndSettle();
      addTearDown(() => latencyVerdicts.useScope(Object()));
      latencyVerdicts.markTested(key, now: DateTime.now().subtract(const Duration(minutes: 1)));
      expect(latencyVerdicts.timedOut(key, urlTestTime: 0), isTrue, reason: '前提：上一次测速写了「超时」');
      await tester.tap(find.byKey(const ValueKey('test-tile')));
      await tester.pump();
      expect(latencyVerdicts.timedOut(key, urlTestTime: 0), isFalse);
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });
  });

  testWidgets('逐个测速时当前节点测不通：主页马上写「超时」，不等整组测速的估算时间', (tester) async {
    final rig = await open(tester, connected: true);
    await tester.pumpAndSettle();
    final node = rig.proxies.state.selectedGroupItem!.tag;
    expect(find.text('超时'), findsNothing, reason: '前提：还没测');
    latencyVerdicts.markNodeFailed(node);
    await tester.pump();
    expect(find.text('超时'), findsOneWidget);
    // 换一次范围，撤下结论和它排着的到期通知
    latencyVerdicts.useScope(Object());
    await tester.pumpAndSettle();
  });

  testWidgets('当前节点测速超时：节点块上面的小字写明可以点它换节点；重新测速后换回「当前节点」', (tester) async {
    final rig = await open(tester, connected: true);
    await tester.pumpAndSettle();
    addTearDown(() => latencyVerdicts.useScope(Object()));
    final tile = find.byKey(const ValueKey('node-tile'));
    Finder inTile(String text) => find.descendant(of: tile, matching: find.text(text));
    const hint = '当前节点测速超时，点这里换节点';
    expect(inTile('当前节点'), findsOneWidget, reason: '前提：还没测');
    expect(inTile(hint), findsNothing);
    final height = tester.getSize(tile).height;

    latencyVerdicts.markNodeFailed(rig.proxies.state.selectedGroupItem!.tag);
    await tester.pumpAndSettle();
    expect(inTile(hint), findsOneWidget);
    expect(inTile('当前节点'), findsNothing);
    expect(tester.getSize(tile).height, height, reason: '提示出现时下面的内容被推动了');
    final tone = AppTone.of(tester.element(inTile(hint)));
    expect(tester.widget<Text>(inTile(hint)).style!.color, tone.bad);

    // 单独等一次重画：后面标记别的节点时也会通知重画，不能靠它撤下提示
    latencyVerdicts.clearNodes([rig.proxies.state.selectedGroupItem!.tag]);
    await tester.pumpAndSettle();
    expect(inTile(hint), findsNothing, reason: '重新测速后提示没有马上撤下');
    expect(inTile('当前节点'), findsOneWidget, reason: '重新测速后小字没有换回「当前节点」');

    // 别的节点测不通，和当前节点无关
    latencyVerdicts.markNodeFailed('node-1');
    await tester.pumpAndSettle();
    expect(inTile(hint), findsNothing, reason: '超时的不是当前节点');
    expect(inTile('当前节点'), findsOneWidget);
    latencyVerdicts.useScope(Object());
    await tester.pumpAndSettle();
  });

  group('手机窄、字大：提示小字只占一行，节点块不变高', () {
    Future<void> check(WidgetTester tester, {required double width, required Locale locale, double textScale = 1}) async {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final rig = await open(tester, locale: locale, height: 900);
      tester.view.physicalSize = Size(width, 900);
      // 带「|」的名字：主行、副行各占一行，延迟变宽也不改变行数；内容高过节点块的最小高度
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      rig.proxies.emit(
        rig.proxies.state.copyWith(
          selectedGroupItem: ClientGroupItem(
            tag: 'node-a | b',
            type: OutboundType.socks,
            urlTestTime: 0,
            urlTestDelay: 0,
          ),
        ),
      );
      await tester.pumpAndSettle();
      addTearDown(() => latencyVerdicts.useScope(Object()));
      final tile = find.byKey(const ValueKey('node-tile'));
      final l10n = S.of(tester.element(tile));
      expect(find.descendant(of: tile, matching: find.text(l10n.selectedProxy)), findsOneWidget, reason: '前提：还没测');
      final height = tester.getSize(tile).height;
      expect(height, greaterThan(64), reason: '前提：内容高过节点块的最小高度');

      latencyVerdicts.markNodeFailed('node-a | b');
      await tester.pumpAndSettle();
      expect(find.descendant(of: tile, matching: find.text(l10n.nodeTimedOutTap)), findsOneWidget, reason: '没有写提示');
      expect(tester.getSize(tile).height, height, reason: '提示折成两行，节点块变高了');
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    }

    testWidgets('宽 320、英文', (tester) async {
      await check(tester, width: 320, locale: const Locale('en'));
    });

    testWidgets('宽 340、字号 1.6 倍、繁体', (tester) async {
      await check(
        tester,
        width: 340,
        locale: const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        textScale: 1.6,
      );
    });
  });

  group('当前节点经过自动选择组、测速超时', () {
    /// 内核给的代理组 [all]，第一个是默认组；[route] 是从默认组到当前节点经过的组。
    (SubscriptionItemEntry, GroupState, List<ClientGroup>) config(List<ClientGroup> all, List<String> route) {
      final tags = {for (final g in all) g.tag};
      final nodes = {for (final g in all) ...g.items!.map((i) => i.tag)}.difference(tags);
      final singBox = SingBox.fromJson({
        'dns': <String, dynamic>{},
        'inbounds': <dynamic>[],
        'route': <String, dynamic>{},
        'outbounds': [
          for (final g in all)
            {
              'type': g.selectable ? 'selector' : 'urltest',
              'tag': g.tag,
              'outbounds': [for (final i in g.items!) i.tag],
            },
          for (final n in nodes)
            n == 'direct'
                ? {'type': 'direct', 'tag': n}
                : {'type': 'socks', 'tag': n, 'server': '127.0.0.1', 'server_port': 1},
        ],
      });
      return (
        SubscriptionItemEntry(singBox: singBox, syncStatus: SyncStatus.success),
        GroupState(groups: [for (final t in route) all.firstWhere((g) => g.tag == t)], defaultGroup: all.first.tag),
        all,
      );
    }

    /// 一个组：成员的第一个是它选中的。成员里 `auto` 是自动选择组，`inner`、`bypass` 是手动选择组，
    /// `direct` 是直连，其余是节点。
    ClientGroup group(String tag, String type, List<String> members) => ClientGroup(
      tag: tag,
      type: type,
      selectable: type == OutboundType.selector,
      selected: members.first,
      isExpand: false,
      items: [
        for (final m in members)
          ClientGroupItem(
            tag: m,
            type: switch (m) {
              'auto' => OutboundType.urltest,
              'inner' || 'bypass' => OutboundType.selector,
              'direct' => OutboundType.direct,
              _ => OutboundType.socks,
            },
            urlTestTime: 0,
            urlTestDelay: 0,
          ),
      ],
    );

    // [outer] 是默认组的类型：它里面选中的是自动选择组 auto，auto 落到 node-0。
    // [inner]：两者中间再隔一层能手动选的组 inner
    (SubscriptionItemEntry, GroupState, List<ClientGroup>) nested(String outer, {bool inner = false}) => config(
      [
        group('proxy', outer, [inner ? 'inner' : 'auto', 'node-0', 'node-1']),
        if (inner) group('inner', OutboundType.selector, ['auto', 'node-0', 'node-1']),
        group('auto', OutboundType.urltest, ['node-0', 'node-1']),
      ],
      ['proxy', if (inner) 'inner', 'auto'],
    );

    Future<void> openWith(WidgetTester tester, (SubscriptionItemEntry, GroupState, List<ClientGroup>) c) async {
      final rig = await open(tester, entry: c.$1, groupState: c.$2);
      rig.vpn.push(rig.vpn.state.copyWith(groups: c.$3));
      await tester.pumpAndSettle();
      expect(rig.proxies.state.selectedGroupItem?.tag, 'node-0', reason: '前提：当前节点是 node-0');
      addTearDown(() => latencyVerdicts.useScope(Object()));
      addTearDown(() => proxiesFocusGroup.value = null);
    }

    const hint = '当前节点测速超时，点这里换节点';

    Future<void> tapNode(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('node-tile')));
      await tester.pump();
      // 测试里没有路由，跳转时抛的只能是这一个异常：只看打开的是哪个代理组
      expect('${tester.takeException()}', contains('No GoRouter found in context'), reason: '点击没有跳转，或抛了别的异常');
    }

    /// 节点块的读屏名称。
    String spoken(WidgetTester tester) => tester.getSemantics(find.byKey(const ValueKey('node-tile'))).label;

    testWidgets('代理组列表只列默认组的成员，选中的是默认组自己的那个成员', (tester) async {
      final c = nested(OutboundType.selector, inner: true);
      await openWith(tester, c);
      await tester.tap(find.byKey(const ValueKey('group-tile')));
      await tester.pumpAndSettle();

      final picker = tester.widget<HomeGroupPicker>(find.byType(HomeGroupPicker));
      expect(picker.options.map((o) => o.tag), ['inner', 'node-0', 'node-1'], reason: 'auto 是 inner 的成员，在默认组里选不了');
      expect(picker.options[picker.selected].tag, 'inner');
      expect(
        find.descendant(of: find.byKey(const ValueKey('group-tile')), matching: find.text('inner (3)')),
        findsOneWidget,
      );
      // 三个成员里一个是代理组：和节点页一样只数节点
      expect(tester.widget<Text>(find.byKey(const ValueKey('proxy-group-count'))).data, ' · 2 个节点');
    });

    testWidgets('读屏名称和看得见的小字一致：能换节点时读提示、节点名和「超时」', (tester) async {
      await openWith(tester, nested(OutboundType.selector));
      expect(spoken(tester), allOf(startsWith('当前节点'), contains('node-0')), reason: '前提：没有超时');

      latencyVerdicts.markNodeFailed('node-0');
      await tester.pumpAndSettle();
      expect(spoken(tester), contains(hint), reason: '屏幕上写了可以换节点，读屏没有读');
      expect(
        spoken(tester).replaceFirst(hint, ''),
        allOf(contains('node-0'), contains('超时')),
        reason: '读屏名称里少了节点名或延迟',
      );
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('没有一组能手动选：读屏名称仍是「当前节点」、节点名和「超时」', (tester) async {
      await openWith(tester, nested(OutboundType.urltest));
      latencyVerdicts.markNodeFailed('node-0');
      await tester.pumpAndSettle();
      expect(
        spoken(tester),
        allOf(startsWith('当前节点'), contains('node-0'), contains('超时')),
        reason: '没有能手动选的组时，读屏名称照旧',
      );
      expect(spoken(tester), isNot(contains('换节点')), reason: '没有能手动选节点的组，读屏却说换节点');
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('外层能手动选：点节点块打开外层那一组；没有超时的时候照旧打开自动选择组', (tester) async {
      await openWith(tester, nested(OutboundType.selector));
      await tapNode(tester);
      expect(proxiesFocusGroup.value, 'auto', reason: '前提：没有超时');

      latencyVerdicts.markNodeFailed('node-0');
      await tester.pumpAndSettle();
      expect(find.text(hint), findsOneWidget);
      await tapNode(tester);
      expect(proxiesFocusGroup.value, 'proxy', reason: '打开的组不能手动选节点');
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('两层都能手动选：点节点块打开离当前节点最近的那一组', (tester) async {
      await openWith(tester, nested(OutboundType.selector, inner: true));
      latencyVerdicts.markNodeFailed('node-0');
      await tester.pumpAndSettle();
      expect(find.text(hint), findsOneWidget, reason: '前提：写了换节点');
      await tapNode(tester);
      expect(proxiesFocusGroup.value, 'inner', reason: '打开的不是离当前节点最近的、能手动选的组');
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('没有一组能手动选：只写「超时」，不写换节点', (tester) async {
      await openWith(tester, nested(OutboundType.urltest));
      latencyVerdicts.markNodeFailed('node-0');
      await tester.pumpAndSettle();
      expect(find.text('超时'), findsOneWidget);
      expect(find.text(hint), findsNothing, reason: '没有能手动选节点的组，却写了换节点');
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('能手动选的组里换过去还是同一个节点、或只剩直连：只写「超时」，不写换节点', (tester) async {
      await openWith(
        tester,
        config(
          [
            group('proxy', OutboundType.selector, ['auto', 'node-0', 'direct']),
            group('auto', OutboundType.urltest, ['node-0']),
          ],
          ['proxy', 'auto'],
        ),
      );
      latencyVerdicts.markNodeFailed('node-0');
      await tester.pumpAndSettle();
      expect(find.text('超时'), findsOneWidget);
      expect(find.text(hint), findsNothing, reason: '没有别的节点可以换，却写了换节点');
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('最近的那一组没有别的可选：点节点块打开外面能换到别的节点的那一组', (tester) async {
      await openWith(
        tester,
        config(
          [
            group('proxy', OutboundType.selector, ['inner', 'node-2']),
            group('inner', OutboundType.selector, ['auto']),
            group('auto', OutboundType.urltest, ['node-0', 'node-1']),
          ],
          ['proxy', 'inner', 'auto'],
        ),
      );
      latencyVerdicts.markNodeFailed('node-0');
      await tester.pumpAndSettle();
      expect(find.text(hint), findsOneWidget);
      await tapNode(tester);
      expect(proxiesFocusGroup.value, 'proxy', reason: '打开的组里没有别的节点可以选');
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('能选的是另一个代理组、它里面有别的节点：写换节点', (tester) async {
      await openWith(
        tester,
        config(
          [
            group('proxy', OutboundType.selector, ['node-0', 'auto']),
            group('auto', OutboundType.urltest, ['node-0', 'node-1']),
          ],
          ['proxy'],
        ),
      );
      latencyVerdicts.markNodeFailed('node-0');
      await tester.pumpAndSettle();
      expect(find.text(hint), findsOneWidget);
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    // 默认组里除了当前节点只有 inner；inner 里是 [members]，其中的 bypass 是手动选择组，里面是 node-1。
    // [unreported]：订阅里有、内核没有报告的组
    Future<void> checkInner(
      WidgetTester tester,
      List<String> members, {
      Set<String> unreported = const {},
      required String reason,
    }) async {
      final c = config(
        [
          group('proxy', OutboundType.selector, ['node-0', 'inner']),
          group('inner', OutboundType.selector, members),
          if (members.contains('bypass')) group('bypass', OutboundType.selector, ['node-1']),
        ],
        ['proxy'],
      );
      await openWith(tester, (c.$1, c.$2, [for (final g in c.$3) if (!unreported.contains(g.tag)) g]));
      latencyVerdicts.markNodeFailed('node-0');
      await tester.pumpAndSettle();
      expect(find.text('超时'), findsOneWidget, reason: '前提：当前节点写了「超时」');
      expect(find.text(hint), findsNothing, reason: reason);
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    }

    testWidgets('嵌套组换不到别的节点，里面只有直连：只写「超时」', (tester) async {
      await checkInner(tester, ['direct'], reason: '成员组里只有直连，却写了换节点');
    });

    testWidgets('嵌套组换不到别的节点，里面只有当前节点和直连：只写「超时」', (tester) async {
      await checkInner(tester, ['node-0', 'direct'], reason: '成员组里只有当前节点和直连，却写了换节点');
    });

    testWidgets('嵌套组换不到别的节点，内核没有报告它：只写「超时」', (tester) async {
      await checkInner(tester, ['node-0', 'node-1'], unreported: {'inner'}, reason: '内核没有报告的成员组被当成了可换的节点');
    });

    testWidgets('嵌套组换不到别的节点，里面除了当前节点只有内核没有报告的组：只写「超时」', (tester) async {
      await checkInner(tester, ['node-0', 'bypass'], unreported: {'bypass'}, reason: '成员组里没有报告的组被当成了可换的节点');
    });

    testWidgets('嵌套组换不到别的节点，外层有别的节点：点节点块打开外层', (tester) async {
      await openWith(
        tester,
        config(
          [
            group('proxy', OutboundType.selector, ['inner', 'node-2']),
            group('inner', OutboundType.selector, ['node-0', 'bypass']),
            group('bypass', OutboundType.selector, ['direct']),
          ],
          ['proxy', 'inner'],
        ),
      );
      latencyVerdicts.markNodeFailed('node-0');
      await tester.pumpAndSettle();
      expect(find.text(hint), findsOneWidget, reason: '外层有别的节点，却没有写换节点');
      await tapNode(tester);
      expect(proxiesFocusGroup.value, 'proxy', reason: '打开的组里除了当前节点只有直连');
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });

    testWidgets('退回整组测速、「超时」是按时间估的：照旧写「超时」，不写换节点', (tester) async {
      await openWith(tester, nested(OutboundType.selector));
      // 没有逐个节点的结论：节点可能还在排队，或者没有测到
      latencyVerdicts.markTested('@home/auto', now: DateTime.now().subtract(const Duration(minutes: 1)));
      await tester.pumpAndSettle();
      expect(find.text('超时'), findsOneWidget, reason: '前提：估算写了「超时」');
      expect(find.text(hint), findsNothing, reason: '节点不一定不通，却写了换节点');
      await tapNode(tester);
      expect(proxiesFocusGroup.value, 'auto', reason: '没有写换节点，点节点块却换了打开的组');
      latencyVerdicts.useScope(Object());
      await tester.pumpAndSettle();
    });
  });

  testWidgets('当前节点测不通、内核里还留着上一次的延迟：主页写「超时」；推来新的记录后写新延迟', (tester) async {
    final rig = await open(tester, connected: true);
    await tester.pumpAndSettle();
    addTearDown(() => latencyVerdicts.useScope(Object()));
    Future<void> record(int time, int delay) async {
      final node = ClientGroupItem(tag: 'node-0', type: OutboundType.socks, urlTestTime: time, urlTestDelay: delay);
      rig.vpn.push(
        rig.vpn.state.copyWith(
          groups: [
            ClientGroup(
              tag: 'proxy',
              type: OutboundType.selector,
              selectable: true,
              selected: 'node-0',
              isExpand: false,
              items: [node],
            ),
          ],
        ),
      );
      // 先让分组状态的通知走完，再换当前节点的记录
      await tester.pump();
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      rig.proxies.emit(rig.proxies.state.copyWith(selectedGroupItem: node));
      await tester.pumpAndSettle();
    }

    await record(100, 88);
    expect(find.text('88 ms', findRichText: true), findsOneWidget, reason: '前提：显示上一次的延迟');
    // 真的测一次：节点不通，内核没有删掉旧记录
    final cubit = GroupCubit(
      vpnBloc: rig.vpn,
      profileCubit: rig.profile,
      subscriptionItemCubit: rig.subscription,
      delayProbe: () =>
          (_) async => const NodeDelayFailed(),
    );
    addTearDown(cubit.close);
    cubit.testGroup(groupTag: 'proxy');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('超时'), findsOneWidget, reason: '本轮测不通，主页没有写「超时」');
    expect(find.text('88 ms', findRichText: true), findsNothing, reason: '本轮测不通，主页还写着上一次的延迟');
    expect(find.bySemanticsLabel(RegExp('node-0.*超时')), findsOneWidget, reason: '读屏没有读「超时」');

    await record(101, 66);
    expect(find.text('超时'), findsNothing, reason: '测通以后主页还写着「超时」');
    expect(find.text('66 ms', findRichText: true), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('node-0.*66')), findsOneWidget);
    // 换一次范围，撤下结论和它排着的到期通知
    latencyVerdicts.useScope(Object());
    await tester.pumpAndSettle();
  });

  testWidgets('一帧之内断开又连上：上一条连接的测速结论照样清掉（不靠重画取样）', (tester) async {
    final rig = await open(tester, connected: true);
    await tester.pumpAndSettle();
    final t0 = DateTime(2030, 1, 1, 12);
    final later = t0.add(LatencyVerdicts.settleFor(1));
    latencyVerdicts.markTested('some-group', now: t0);
    expect(latencyVerdicts.timedOut('some-group', urlTestTime: 0, now: later), isTrue, reason: '前提：有一条结论');
    // 中间不重画
    rig.vpn.push(rig.vpn.state.copyWith(proxyState: const ProxyStopping()));
    rig.vpn.push(rig.vpn.state.copyWith(proxyState: const ProxyStarting()));
    rig.vpn.push(rig.vpn.state.copyWith(proxyState: const ProxyStarted()));
    await tester.pump();
    expect(latencyVerdicts.timedOut('some-group', urlTestTime: 0, now: later), isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets('切到直连以后断开：「连接后使用」写直连，不把直连和上一个节点拼在一起', (tester) async {
    final rig = await open(tester, connected: true);
    await tester.pumpAndSettle();
    // 先换一次模式，让页面记下当前节点
    rig.vpn.push(
      rig.vpn.state.copyWith(
        clashMode: ClientClashMode(modes: const ['Rule', 'direct', 'global'], currentMode: ClashMode.global),
      ),
    );
    await tester.pumpAndSettle();
    expect(SettingsStorage.instance.lastUsedFor(1)?.node, 'node-0', reason: '前提：记着上一个节点');
    rig.vpn.push(
      rig.vpn.state.copyWith(
        clashMode: ClientClashMode(modes: const ['Rule', 'direct', 'global'], currentMode: ClashMode.direct),
      ),
    );
    await tester.pumpAndSettle();
    expect(SettingsStorage.instance.lastUsedFor(1)?.mode, ClashMode.direct);
    rig.vpn.push(rig.vpn.state.copyWith(proxyState: const ProxyStopped()));
    await tester.pumpAndSettle();
    final tile = find.byKey(const ValueKey('node-off'));
    expect(tile, findsOneWidget);
    final l10n = S.of(tester.element(tile));
    expect(find.descendant(of: tile, matching: find.text(l10n.directNoProxy)), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.textContaining('node-0')), findsNothing);
  });

  testWidgets('页头的状态词：直连时写「直连中」，换回规则写「已连接」', (tester) async {
    final rig = await open(tester, connected: true);
    await tester.pumpAndSettle();
    final word = find.byType(StatusWord);
    Finder said(String text) => find.descendant(of: word, matching: find.text(text));
    expect(said('已连接'), findsOneWidget);
    for (final (mode, text) in [(ClashMode.direct, '直连中'), ('Rule', '已连接')]) {
      rig.vpn.push(
        rig.vpn.state.copyWith(
          clashMode: ClientClashMode(modes: const ['Rule', 'direct', 'global'], currentMode: mode),
        ),
      );
      await tester.pumpAndSettle();
      expect(said(text), findsOneWidget);
    }
  });

  testWidgets('页头：图标、应用名和状态圆点在同一条中线上（中文、英文）', (tester) async {
    for (final locale in const [Locale('zh'), Locale('en')]) {
      await open(tester, connected: true, locale: locale);
      await tester.pumpAndSettle();
      final dot = tester.getCenter(find.byKey(const ValueKey('status-dot'))).dy;
      expect(tester.getCenter(find.byType(SvgPicture)).dy, moreOrLessEquals(dot, epsilon: 0.01), reason: '$locale');
      expect(tester.getCenter(find.text('Clash Sing')).dy, moreOrLessEquals(dot, epsilon: 0.01), reason: '$locale');
    }
  });

  testWidgets('刷新键在加载中也能点：重新取；上一次晚回来的结果不算', (tester) async {
    final pending = <Completer<IpModel?>>[];
    final rig = await open(
      tester,
      connected: false,
      ipLoader: () {
        pending.add(Completer<IpModel?>());
        return pending.last.future;
      },
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(rig.ipCalls, 1);
    expect(rig.connect.state.isLoading, isTrue);

    await tester.tap(find.byIcon(CsIcons.refresh));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(rig.ipCalls, 2, reason: '加载中点刷新键没有重新取');

    // 上一次的结果这时才回来：不盖掉新的这一次
    pending.first.complete(IpModel(ip: '192.0.2.99', version: IpVersion.ipv4));
    await tester.pump();
    expect(rig.connect.state.isLoading, isTrue);
    expect(find.textContaining('192.0.2.99'), findsNothing);

    pending.last.complete(IpModel(ip: '198.51.100.1', version: IpVersion.ipv4));
    await tester.pumpAndSettle();
    expect(find.textContaining('198.51.100.1'), findsOneWidget);
  });

  group('连接失败：读数行右边空着（原因写在电源键上方，见 power_hint_test）', () {
    testWidgets('失败后页头是「连接失败」，读数行右边不写原因也不写「再点一次重试」；开始连接后页头换掉', (tester) async {
      final rig = await open(tester, connected: false);
      const error = 'PlatformException(VPN_PERMISSION_DENIED, denied, null, null)';
      rig.vpn.push(const VpnState().copyWith(error: error, failure: VpnErrorText.kindOf(error)));
      await tester.pumpAndSettle();
      expect(find.text('连接失败'), findsOneWidget);
      final strip = find.byKey(const ValueKey('home-strip'));
      expect(find.descendant(of: strip, matching: find.textContaining('重试')), findsNothing);
      expect(find.descendant(of: strip, matching: find.textContaining('VPN')), findsNothing);
      expect(tester.getRect(strip).height, 48);
      // error 是一次性字段，清掉以后页头仍是「连接失败」
      rig.vpn.push(rig.vpn.state.copyWith(clientStatus: null));
      await tester.pumpAndSettle();
      expect(find.text('连接失败'), findsOneWidget);
      rig.vpn.push(rig.vpn.state.copyWith(proxyState: const ProxyStarting()));
      await tester.pumpAndSettle();
      expect(find.text('连接失败'), findsNothing);
    });
  });

  testWidgets('英文界面的出口那一行写「Exit IP」', (tester) async {
    await open(tester, locale: const Locale('en'));
    await tester.pumpAndSettle();
    expect(find.text('Exit IP '), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('上行、下行网速用同一个单位写，一眼比得出大小', (tester) async {
    final rig = await open(tester);
    rig.vpn.push(
      _connected().copyWith(
        clientStatus: ClientStatus(
          memory: 1,
          goroutines: 1,
          connectionsIn: 1,
          connectionsOut: 1,
          trafficAvailable: true,
          uplink: 234906,
          downlink: 3355443,
          uplinkTotal: 1,
          downlinkTotal: 1,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('↑ 0.2 MB/s', findRichText: true), findsOneWidget);
    expect(find.text('↓ 3.2 MB/s', findRichText: true), findsOneWidget);
  });
}

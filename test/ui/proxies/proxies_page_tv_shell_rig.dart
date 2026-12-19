import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/main/tv/main_page_tv.dart';
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_grow_helper.dart';
import '../../helpers/tv_mode_helper.dart';

/// 电视节点页放在 App 的壳里（主屏、节点页两个分支）的测试架：连接状态、选中链路、分组、订阅
/// 都能中途推送新的值，节点页始终是同一个实例。
class TvProxiesRig {
  TvProxiesRig._(this.tester, this.router, this.vpn, this.profile, this.group, this.proxies);

  final WidgetTester tester;
  final GoRouter router;
  final PushVpnBloc vpn;
  final ProfileCubit profile;
  final PushGroupCubit group;
  final PushProxiesCubit proxies;

  /// [live] 是正在用的组（选中链路的最后一组），默认第一组。[at] 是打开时所在的分支。
  static Future<TvProxiesRig> pump(
    WidgetTester tester, {
    required List<ClientGroup> groups,
    String? live,
    bool connected = true,
    String at = '/proxies',
  }) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);

    final vpn = PushVpnBloc(connected);
    addTearDown(vpn.close);
    final profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    addTearDown(profile.close);
    final proxies = PushProxiesCubit(groups);
    addTearDown(proxies.close);
    final group = PushGroupCubit(chainOf(groups, live));
    addTearDown(group.close);

    final router = GoRouter(
      initialLocation: at,
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (c, s, shell) => MainPageTv(navigationShell: shell),
          branches: [
            StatefulShellBranch(routes: [
              GoRoute(
                path: '/',
                builder: (c, s) => Scaffold(
                  body: TvCard(key: const ValueKey('home'), onActivate: () {}, child: const Text('home')),
                ),
              ),
            ]),
            StatefulShellBranch(routes: [GoRoute(path: '/proxies', builder: (c, s) => const ProxiesPage())]),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MultiBlocProvider(
      providers: [
        BlocProvider<VpnBloc>.value(value: vpn),
        BlocProvider<ProfileCubit>.value(value: profile),
        BlocProvider<ProxiesCubit>.value(value: proxies),
        BlocProvider<GroupCubit>.value(value: group),
      ],
      child: MaterialApp.router(
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
      ),
    ));
    final rig = TvProxiesRig._(tester, router, vpn, profile, group, proxies);
    await rig.settle();
    return rig;
  }

  /// 有限次数的推帧：焦点、滚动和放大都走完
  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> press(LogicalKeyboardKey key, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyEvent(key);
      await settle();
    }
  }

  Future<void> go(String path) async {
    router.go(path);
    await settle();
  }

  /// 断开：内核停下，选中链路清空，各组的选中项和延迟也没有了
  Future<void> disconnect() async {
    vpn.push(const VpnState(proxyState: ProxyStopped()));
    group.push(const []);
    await settle();
  }

  Future<void> connect({String? live}) async {
    vpn.push(const VpnState(proxyState: ProxyStarted()));
    group.push(chainOf(proxies.state.groups, live));
    await settle();
  }

  Future<void> pushGroups(List<ClientGroup> groups) async {
    proxies.push(groups);
    await settle();
  }

  /// [key] 这一项自己的焦点节点
  FocusNode nodeOf(String key) => Focus.of(
    tester.element(
      find
          .descendant(
            of: find.byKey(ValueKey(key), skipOffstage: false),
            matching: find.byType(TvSurface, skipOffstage: false),
            skipOffstage: false,
          )
          .first,
    ),
  );

  /// 拿着主焦点的那一项的 key；没有这样的项时写明焦点在哪里
  String get focusedKey {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null || !context.mounted) return '没有焦点';
    var found = '不在任何一项上：${FocusManager.instance.primaryFocus}';
    bool visit(Element element) {
      final key = element.widget.key;
      if (key is ValueKey<String> && (element.widget is TvCard || element.widget is StatelessWidget)) {
        if (key.value.startsWith('tv-group-item-') ||
            key.value.startsWith('tv-proxy-card-') ||
            key.value == 'tv-proxies-test' ||
            key.value == 'home' ||
            key.value == 'dialog') {
          found = key.value;
          return false;
        }
      }
      return true;
    }

    if (visit(context as Element)) context.visitAncestorElements(visit);
    return found;
  }

  /// 网格上方写的组名：正在显示的是哪一组
  String get shownGroup =>
      tester.widget<Text>(find.byKey(const ValueKey('tv-proxies-group-name'), skipOffstage: false)).data!;

  Rect rectOf(String key) => tester.getRect(find.byKey(ValueKey(key), skipOffstage: false));

  /// [key] 拿着主焦点、按得动，并且整个在包着它的滚动区域的可见范围里
  void expectFocused(String key, {String? reason}) {
    expect(focusedKey, key, reason: reason);
    expect(nodeOf(key).canRequestFocus, isTrue, reason: '$key 拿着焦点却按不动');
    if (key.startsWith('tv-proxies-test')) return;
    expectInView(key);
  }

  void expectInView(String key) {
    final viewport = viewportRectOf(tester, find.byKey(ValueKey(key), skipOffstage: false));
    final rect = rectOf(key);
    expect(
      rect.top >= viewport.top - 0.01 && rect.bottom <= viewport.bottom + 0.01,
      isTrue,
      reason: '$key 没有完整露出来：$rect 不在 $viewport 里',
    );
  }

  /// 画成有焦点样子的项
  List<String> get paintedFocused => [
    for (final e in find.byWidgetPredicate((w) => w is TvSurface && w.focused).evaluate())
      () {
        var name = '?';
        e.visitAncestorElements((a) {
          final key = a.widget.key;
          if (key is ValueKey<String>) name = key.value;
          return key is! ValueKey<String>;
        });
        return name;
      }(),
  ];

  /// 左边组列表滚到了哪里
  double get groupListOffset => tester
      .state<ScrollableState>(
        find.ancestor(of: find.byKey(const ValueKey('tv-group-item-0')), matching: find.byType(Scrollable)).first,
      )
      .position
      .pixels;

  /// 弹一个压在整个壳上面的对话框，里面一项拿着焦点（[showTvDialog] 的 root 为假时弹在这一页自己的导航里）
  Future<void> openDialog() async {
    showTvDialog();
    await settle();
  }

  void showTvDialog({bool autofocus = true, bool root = true}) {
    showDialog<void>(
      useRootNavigator: root,
      context: tester.element(find.byType(ProxiesPage)),
      builder: (c) => Center(
        child: TvCard(key: const ValueKey('dialog'), autofocus: autofocus, onActivate: () {}, child: const Text('dialog')),
      ),
    );
  }

  Future<void> closeDialog({bool root = true}) async {
    Navigator.of(tester.element(find.byKey(const ValueKey('dialog'))), rootNavigator: root).pop();
    await settle();
  }
}

List<ClientGroup> chainOf(List<ClientGroup> groups, String? live) =>
    groups.isEmpty ? const [] : [live == null ? groups.first : groups.firstWhere((g) => g.tag == live)];

/// 一组节点。[delays] 给出时每个节点都测过速，延迟按位置取。
ClientGroup tvGroup(
  String tag,
  List<String> nodes, {
  String? selected,
  bool selectable = true,
  Map<String, int> delays = const {},
}) => ClientGroup(
  tag: tag,
  type: selectable ? OutboundType.selector : OutboundType.urltest,
  selectable: selectable,
  selected: selected ?? nodes.firstOrNull ?? '',
  isExpand: false,
  items: [
    for (final node in nodes)
      ClientGroupItem(
        tag: node,
        type: OutboundType.selector,
        urlTestTime: delays[node] == null ? 0 : 1000,
        urlTestDelay: delays[node] ?? 0,
      ),
  ],
);

/// 能推送连接状态的 VpnBloc 替身
class PushVpnBloc extends VpnBloc {
  PushVpnBloc(bool connected)
    : _current = VpnState(proxyState: connected ? const ProxyStarted() : const ProxyStopped()),
      super(singBox: NoopFlutterSingBox());

  VpnState _current;

  @override
  VpnState get state => _current;

  void push(VpnState next) {
    _current = next;
    // ignore: invalid_use_of_visible_for_testing_member
    emit(next);
  }
}

/// 能推送选中链路的 GroupCubit 替身
class PushGroupCubit extends GroupCubit {
  PushGroupCubit(List<ClientGroup> chain)
    : _current = GroupState(groups: chain),
      super(
        vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
        profileCubit: ProfileCubit(vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()), initialProfileId: 0),
        subscriptionItemCubit: SubscriptionItemCubit(),
      );

  GroupState _current;

  @override
  GroupState get state => _current;

  void push(List<ClientGroup> chain) {
    _current = GroupState(groups: chain);
    // ignore: invalid_use_of_visible_for_testing_member
    emit(_current);
  }
}

/// 能推送分组的 ProxiesCubit 替身；测速请求记在 [tested] 里，不真的发
class PushProxiesCubit extends ProxiesCubit {
  PushProxiesCubit(List<ClientGroup> groups)
    : _current = _stateOf(groups),
      super(
        vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
        profileCubit: ProfileCubit(vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()), initialProfileId: 1),
        subscriptionItemCubit: SubscriptionItemCubit(),
        groupCubit: PushGroupCubit(const []),
      );

  ProxiesState _current;

  int _pushes = 0;

  final List<({String? groupTag, void Function()? onFallback})> tested = [];

  /// 换节点的请求：(组, 节点)
  final List<(String, String)> picked = [];

  @override
  void selectProxy({required String groupTag, required String outboundTag}) => picked.add((groupTag, outboundTag));

  @override
  ProxiesState get state => _current;

  void push(List<ClientGroup> groups) {
    _current = _stateOf(groups);
    // 基类记着的状态和这里的对不上，推空分组时会被当成没有变化丢掉：先推一个不一样的
    // ignore: invalid_use_of_visible_for_testing_member
    emit(_stateOf([tvGroup('push-${_pushes++}', const ['x'])]));
    // ignore: invalid_use_of_visible_for_testing_member
    emit(_current);
  }

  @override
  void testGroup({String? groupTag, void Function()? onFallback}) =>
      tested.add((groupTag: groupTag, onFallback: onFallback));

  static ProxiesState _stateOf(List<ClientGroup> groups) => ProxiesState(
    groups: groups,
    groupItems: {for (final g in groups) ...?g.items},
  );
}

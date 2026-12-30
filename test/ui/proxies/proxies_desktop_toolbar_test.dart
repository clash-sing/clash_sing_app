import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart' show latencyTesting;
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/menu_semantics.dart';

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

  /// 测试里换一套代理组。
  List<ClientGroup>? groupsOverride;

  static final _items = [
    for (var i = 0; i < 6; i++)
      ClientGroupItem(tag: 'node-$i', type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0),
  ];

  static final _others = [
    for (var i = 0; i < 2; i++)
      ClientGroupItem(tag: 'other-$i', type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0),
  ];

  @override
  ProxiesState get state => groupsOverride != null
      ? ProxiesState(groups: groupsOverride!, groupItems: {for (final g in groupsOverride!) ...?g.items})
      : ProxiesState(
    groups: [
      ClientGroup(
        tag: 'proxy',
        type: OutboundType.selector,
        selectable: true,
        selected: 'node-0',
        isExpand: false,
        items: _items,
      ),
      ClientGroup(
        tag: 'second',
        type: OutboundType.selector,
        selectable: true,
        selected: 'other-0',
        isExpand: false,
        items: _others,
      ),
    ],
    groupItems: {..._items, ..._others},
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

  Future<void> pump(WidgetTester tester, {double width = 700, double textScale = 1, Locale locale = const Locale('zh')}) async {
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
          locale: locale,
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          builder: textScale == 1
              ? null
              : (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child!,
                ),
          home: const DesktopShellScope(child: ProxiesPageMobile()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final search = find.byKey(const ValueKey('proxies-search'));

  testWidgets('电脑上窗口宽：左边一列代理组（组名、怎么选、选中的节点），右边是这一组的节点；上面没有标签', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(tester, width: 1300);
      final rail = find.byKey(const ValueKey('proxies-group-rail'));
      expect(rail, findsOneWidget);
      expect(find.byKey(const ValueKey('proxies-group-tabs')), findsNothing);
      // 每一组一行：组名，下面写怎么选和选中的节点
      expect(find.descendant(of: rail, matching: find.text('proxy')), findsOneWidget);
      expect(find.descendant(of: rail, matching: find.text('second')), findsOneWidget);
      expect(find.descendant(of: rail, matching: find.text('手动选择 · node-0')), findsOneWidget);
      expect(find.descendant(of: rail, matching: find.text('手动选择 · other-0')), findsOneWidget);
      // 节点在右边：搜索框、列头都在组列表的右边
      final railRect = tester.getRect(rail);
      expect(tester.getRect(search).left, greaterThan(railRect.right));
      expect(tester.getRect(find.text('名称')).left, greaterThan(railRect.right));
      expect(find.text('node-1'), findsOneWidget);
      // 点另一组：右边换成那一组的节点
      await tester.tap(find.descendant(of: rail, matching: find.text('second')));
      await tester.pumpAndSettle();
      expect(find.text('other-1'), findsOneWidget);
      expect(find.text('node-1'), findsNothing);
      // 选中的那一组读屏读得到
      final secondRow = find.ancestor(of: find.descendant(of: rail, matching: find.text('second')), matching: find.byType(Tile)).first;
      expect(tester.getSemantics(secondRow), isSemantics(isButton: true, isSelected: true));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('电脑上窗口宽、代理组很多：换到列表下面的组时，左边那一列跟着滚到看得见的地方', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      proxies.groupsOverride = [
        for (var g = 0; g < 30; g++)
          ClientGroup(
            tag: 'group-$g',
            type: OutboundType.selector,
            selectable: true,
            selected: 'n$g-0',
            isExpand: false,
            items: [ClientGroupItem(tag: 'n$g-0', type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0)],
          ),
      ];
      await pump(tester, width: 1300);
      final rail = find.byKey(const ValueKey('proxies-group-rail'));
      final railRect = tester.getRect(rail);
      // 主页上点「全部节点」看第 26 组
      proxiesFocusGroup.value = 'group-25';
      await tester.pumpAndSettle();
      expect(find.text('n25-0'), findsOneWidget, reason: '右边换成了这一组');
      final row = find.descendant(of: rail, matching: find.text('group-25'));
      expect(row, findsOneWidget);
      final rowRect = tester.getRect(row);
      expect(rowRect.top, greaterThanOrEqualTo(railRect.top));
      expect(rowRect.bottom, lessThanOrEqualTo(railRect.bottom));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('电脑上窗口不宽：仍是上面一排代理组标签，没有左边那一列', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(tester, width: 900);
      expect(find.byKey(const ValueKey('proxies-group-rail')), findsNothing);
      expect(find.byKey(const ValueKey('proxies-group-tabs')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('电脑上窗口不宽：搜索框、代理组标签、列头三层之间各留出至少 8 的空；列头是常规字重', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(tester, width: 900);
      final tabs = tester.getRect(find.byKey(const ValueKey('proxies-group-tabs')));
      final pill = tester.getRect(find.descendant(of: find.byKey(const ValueKey('proxies-group-tabs')), matching: find.text('proxy')));
      final header = tester.getRect(find.text('名称'));
      expect(tabs.top - tester.getRect(search).bottom, greaterThanOrEqualTo(8));
      // 标签的字到列头的字：中间隔着胶囊的下半截，再留出一段
      expect(header.top - tabs.bottom, greaterThanOrEqualTo(8));
      expect(header.top - pill.bottom, greaterThan(16));
      expect(tester.widget<Text>(find.text('名称')).style?.fontWeight, FontWeight.w400);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('平板（触控，走同一个框架）：没连接时没有那一条说明', (tester) async {
    await pump(tester);
    vpn.push(const VpnState());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('proxies-not-connected')), findsNothing);
  });

  testWidgets('平板（触控）：搜索框高 48；「排序」弹出的每一项高 48', (tester) async {
    await pump(tester, width: 1000);
    expect(tester.getSize(search).height, 48);
    await tester.tap(find.byKey(const ValueKey('proxies-sort-inline')));
    await tester.pumpAndSettle();
    final items = find.byType(PopupMenuItem<int>);
    expect(items, findsNWidgets(3));
    for (var i = 0; i < 3; i++) {
      expect(tester.getSize(items.at(i)).height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('窗口很宽：单列时「测速」和下面的表右边对齐；多列占满时在最右', (tester) async {
    final test = find.byKey(const ValueKey('proxies-test'));
    SettingsStorage().proxiesViewMode = 1;
    await pump(tester, width: 1400);
    expect(tester.getRect(test).right, closeTo(tester.getRect(find.byType(ProxyTile).first).right, 14));
    SettingsStorage().proxiesViewMode = 0;
    await tester.pumpWidget(const SizedBox());
    await pump(tester, width: 1400);
    expect(tester.getRect(test).right, greaterThan(1370));
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('窗口很宽、没连接：说明那一条和工具栏停在同一条右边线（单列时跟着表收，多列时占满）', (tester) async {
    final note = find.byKey(const ValueKey('proxies-not-connected'));
    final test = find.byKey(const ValueKey('proxies-test'));
    SettingsStorage().proxiesViewMode = 1;
    await pump(tester, width: 1600);
    vpn.push(const VpnState());
    await tester.pumpAndSettle();
    expect(tester.getRect(note).right, moreOrLessEquals(tester.getRect(test).right, epsilon: 0.5));
    // 「连接」键在表的右边线以内，不在窗口另一头
    expect(
      tester.getRect(find.byKey(const ValueKey('proxies-connect'))).right,
      lessThanOrEqualTo(tester.getRect(find.byType(ProxyTile).first).right + 0.5),
    );
    SettingsStorage().proxiesViewMode = 0;
    await tester.pumpWidget(const SizedBox());
    await pump(tester, width: 1600);
    vpn.push(const VpnState());
    await tester.pumpAndSettle();
    expect(tester.getRect(note).right, moreOrLessEquals(tester.getRect(test).right, epsilon: 0.5));
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('平板（触控）横屏、单列：一行最宽 640，工具栏的右边跟着行收', (tester) async {
    SettingsStorage().proxiesViewMode = 1;
    await pump(tester, width: 1064);
    final row = tester.getRect(find.byType(ProxyTile).first);
    expect(row.width, 640);
    expect(row.left, lessThan(30));
    expect(
      tester.getRect(find.byKey(const ValueKey('proxies-view-inline'))).right,
      moreOrLessEquals(row.right, epsilon: 0.5),
    );
  });

  testWidgets('没连接、列表在：上面有一条说明（连接后才能换节点和测延迟）和一颗「连接」；连上以后没有', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(tester);
      final note = find.byKey(const ValueKey('proxies-not-connected'));
      expect(note, findsNothing);
      vpn.push(const VpnState());
      await tester.pumpAndSettle();
      expect(note, findsOneWidget);
      expect(find.descendant(of: note, matching: find.textContaining('连接后才能')), findsOneWidget);
      final connect = find.byKey(const ValueKey('proxies-connect'));
      expect(tester.getSemantics(connect).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      // 和别的按钮同一个字重
      expect(tester.widget<Text>(find.descendant(of: connect, matching: find.byType(Text))).style?.fontWeight, FontWeight.w700);
      // 在工具栏的上面
      expect(tester.getRect(note).bottom, lessThanOrEqualTo(tester.getRect(search).top));
      // 连接中、断开中不写这一条（这时再点「连接」会重发一次启动）
      vpn.push(const VpnState(proxyState: ProxyStarting()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(note, findsNothing);
      vpn.push(const VpnState(proxyState: ProxyStopping()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(note, findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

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

  testWidgets('视图那一颗和排序一样写成「前缀 + 现在的值」：看得出是能切换的视图选项', (tester) async {
    SettingsStorage().proxiesViewMode = 1;
    await pump(tester);
    final view = find.byKey(const ValueKey('proxies-view-inline'));
    expect(find.descendant(of: view, matching: find.text('视图 单列')), findsOneWidget);
    // 和「排序」一样后面带下拉箭头，点了出菜单，当前那一项打勾
    expect(find.descendant(of: view, matching: find.byIcon(CsIcons.expandMore)), findsOneWidget);
    await tester.tap(view);
    await tester.pumpAndSettle();
    final grid = find.textContaining(RegExp(r'^(双列|多列)$')).last;
    expect(grid, findsOneWidget);
    expect(SettingsStorage().proxiesViewMode, 1, reason: '只打开菜单，还没换');
    await tester.tap(grid);
    await tester.pumpAndSettle();
    expect(SettingsStorage().proxiesViewMode, 0);
    expect(find.descendant(of: view, matching: find.textContaining(RegExp(r'^视图 (双列|多列)$'))), findsOneWidget);
  });

  testWidgets('英文：排序和视图两颗写成「名称: 值」，不读成两个动作；中文仍是「名称 值」', (tester) async {
    SettingsStorage().proxiesViewMode = 1;
    await pump(tester, locale: const Locale('en'));
    expect(find.descendant(of: find.byKey(const ValueKey('proxies-sort-inline')), matching: find.text('Sort: Default')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('proxies-view-inline')), matching: find.text('View: List')), findsOneWidget);
    await pump(tester);
    expect(find.descendant(of: find.byKey(const ValueKey('proxies-sort-inline')), matching: find.text('排序 默认')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('proxies-view-inline')), matching: find.text('视图 单列')), findsOneWidget);
  });

  testWidgets('读屏：右键菜单的「复制名称」挂在每一行自己身上', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    for (final name in ['node-0', 'node-1']) {
      expectMenuActionOnRow(tester, find.widgetWithText(ProxyTile, name), '复制名称');
    }
    handle.dispose();
  });

  testWidgets('窗口很宽（最大化）：单列的行铺满右边那一栏，左右留得一样；多出来的宽类型那一列也分到，列头和行对齐', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      SettingsStorage().proxiesViewMode = 1;
      await pump(tester, width: 1600);
      final wide = tester.getRect(find.byType(ProxyTile).first);
      // 这么宽时左边是代理组那一列：表在它右边
      final rail = tester.getRect(find.byKey(const ValueKey('proxies-group-rail')));
      expect(wide.right, 1600 - 14);
      expect(wide.left - rail.right, closeTo(14, 1));
      // 类型那一列和列头对齐，也变宽了
      double header() => tester.getRect(find.text('类型')).left;
      final type = find.descendant(of: find.byType(ProxyTile).first, matching: find.text('SOCKS'));
      expect(tester.getRect(type).left, header());
      final typeAt1600 = wide.right - header();
      await pump(tester, width: 1040);
      expect(typeAt1600, greaterThan(tester.getRect(find.byType(ProxyTile).first).right - header()));
      await pump(tester, width: 700);
      final normal = tester.getRect(find.byType(ProxyTile).first);
      expect(normal.right, greaterThan(700 - 30));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('窗口很宽（最大化）：单列时工具栏右边的视图键和行的右边对齐；多列时工具栏仍占满', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      SettingsStorage().proxiesViewMode = 1;
      await pump(tester, width: 1600);
      final row = tester.getRect(find.byType(ProxyTile).first);
      final view = tester.getRect(find.byKey(const ValueKey('proxies-view-inline')));
      expect(view.right, moreOrLessEquals(row.right, epsilon: 0.5));
      // 普通宽度下行占满，工具栏也占满
      await pump(tester, width: 700);
      expect(
        tester.getRect(find.byKey(const ValueKey('proxies-view-inline'))).right,
        moreOrLessEquals(tester.getRect(find.byType(ProxyTile).first).right, epsilon: 0.5),
      );
      // 多列：列跟着窗口排满，工具栏不收
      SettingsStorage().proxiesViewMode = 0;
      await tester.pumpWidget(const SizedBox());
      await pump(tester, width: 1600);
      expect(tester.getRect(find.byKey(const ValueKey('proxies-view-inline'))).right, greaterThan(1600 - 30));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('字号放大：偏好多列但列表放不下多列时，工具栏没有视图键', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      SettingsStorage().proxiesViewMode = 0;
      await pump(tester, width: 960, textScale: 1.6);
      expect(find.byType(ProxyTile), findsWidgets);
      expect(find.byType(GridView), findsNothing);
      expect(find.byKey(const ValueKey('proxies-view-inline')), findsNothing);
      // 退回单列的表铺满，工具栏的右边和行的右边对齐
      expect(tester.getRect(find.byType(ProxyTile).first).right, 960 - 14);
      expect(
        tester.getRect(find.byKey(const ValueKey('proxies-sort-inline'))).right,
        moreOrLessEquals(tester.getRect(find.byType(ProxyTile).first).right, epsilon: 0.5),
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('字号放大：偏好单列、列表也放不下多列时，工具栏的右边跟着行的右边收', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      SettingsStorage().proxiesViewMode = 1;
      await pump(tester, width: 960, textScale: 1.6);
      expect(find.byType(ProxyTile), findsWidgets);
      expect(find.byKey(const ValueKey('proxies-view-inline')), findsNothing);
      expect(
        tester.getRect(find.byKey(const ValueKey('proxies-sort-inline'))).right,
        moreOrLessEquals(tester.getRect(find.byType(ProxyTile).first).right, epsilon: 0.5),
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('字号放大：偏好单列而列表放得下多列时，工具栏有视图键', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      SettingsStorage().proxiesViewMode = 1;
      await pump(tester, width: 2560, textScale: 1.85);
      expect(find.byType(ProxyTile), findsWidgets);
      expect(find.byType(GridView), findsNothing);
      expect(find.byKey(const ValueKey('proxies-view-inline')), findsOneWidget);
      // 视图键的右边和行的右边对齐
      expect(
        tester.getRect(find.byKey(const ValueKey('proxies-view-inline'))).right,
        moreOrLessEquals(tester.getRect(find.byType(ProxyTile).first).right, epsilon: 0.5),
      );
      // 点它、在菜单里选多列：真的切到多列
      await tester.tap(find.byKey(const ValueKey('proxies-view-inline')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(RegExp(r'^(双列|多列)$')).last);
      await tester.pumpAndSettle();
      expect(find.byType(GridView), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('窗口窄到放不下排序和视图：它们让出去，留一颗「…」能进原来的面板', (tester) async {
    for (final width in [400.0, 460.0]) {
      await pump(tester, width: width);
      expect(find.byKey(const ValueKey('proxies-view-inline')), findsNothing, reason: '宽 $width');
      expect(find.byKey(const ValueKey('proxies-more')), findsOneWidget, reason: '宽 $width');
      await tester.tap(find.byKey(const ValueKey('proxies-more')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('proxies-sort')), findsOneWidget, reason: '宽 $width');
      expect(find.byKey(const ValueKey('proxies-view')), findsOneWidget, reason: '宽 $width');
      expect(find.bySemanticsLabel('排序，视图'), findsOneWidget, reason: '读屏打开面板时读出名字');
      await tester.pumpWidget(const SizedBox());
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('嵌在主页里的那一份不接「打开哪个代理组」：那是给完整的节点页的', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(700, 700);
    addTearDown(tester.view.reset);
    addTearDown(() => proxiesFocusGroup.value = null);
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
          home: const DesktopShellScope(child: ProxiesPageMobile(embedded: true, group: 'proxy')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 嵌入的样子：没有标题，没有搜索框，有测速
    expect(find.text('节点'), findsNothing);
    expect(find.byKey(const ValueKey('proxies-search')), findsNothing);
    expect(find.byKey(const ValueKey('proxies-test')), findsOneWidget);
    proxiesFocusGroup.value = 'proxy';
    await tester.pump();
    expect(proxiesFocusGroup.value, 'proxy', reason: '被嵌入的那一份拿走了');
    // 测延迟的快捷键分两份：主页的归它，节点页的不归它
    proxiesTestRequest.value++;
    await tester.pump();
    expect(latencyTesting.value, isFalse);
    homeTestRequest.value++;
    await tester.pump();
    expect(latencyTesting.value, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 11));
  });

  for (final embedded in [true, false]) {
    testWidgets('${embedded ? '主页里的' : '节点页的'}节点放不下，macOS：下沿渐隐，看得出下面还有；Windows 不渐隐', (tester) async {
      vpn.push(const VpnState(proxyState: ProxyStarted()));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(700, 300);
      addTearDown(tester.view.reset);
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
            home: DesktopShellScope(child: ProxiesPageMobile(embedded: embedded, group: embedded ? 'proxy' : null)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final faded = find.ancestor(of: find.byType(ProxyTile).first, matching: find.byType(ShaderMask));
      expect(faded, defaultTargetPlatform == TargetPlatform.macOS ? findsOneWidget : findsNothing);
    }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));
  }

  testWidgets('节点页左边一列代理组放不下，macOS：下沿渐隐；Windows 不渐隐', (tester) async {
    proxies.groupsOverride = [
      for (var i = 0; i < 30; i++)
        ClientGroup(
          tag: 'group-$i',
          type: OutboundType.selector,
          selectable: true,
          selected: 'node-0',
          isExpand: false,
          items: _FakeProxiesCubit._items,
        ),
    ];
    await pump(tester, width: 1300);
    final rail = find.byKey(const ValueKey('proxies-group-rail'));
    expect(
      find.ancestor(of: rail, matching: find.byType(ShaderMask)),
      defaultTargetPlatform == TargetPlatform.macOS ? findsOneWidget : findsNothing,
    );
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  // 默认出站是单个节点：主页写着没有节点，不能去测看不见的那一组
  testWidgets('嵌在主页里、要显示的那一组不在：测延迟的快捷键不测别的组', (tester) async {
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
          home: const DesktopShellScope(child: ProxiesPageMobile(embedded: true, group: 'node-a')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('proxies-test')), findsNothing, reason: '前提：没有列出节点');
    homeTestRequest.value++;
    await tester.pump();
    expect(latencyTesting.value, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 11));
  });

  testWidgets('电脑上嵌在主页里：比一张表宽时排成多列，铺满整个宽度；不够宽时仍是一张表（节点页选的视图不管这里）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      SettingsStorage().proxiesViewMode = 1;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      vpn.push(const VpnState(proxyState: ProxyStarted()));
      Future<void> at(double width) async {
        tester.view.physicalSize = Size(width, 700);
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
              home: const DesktopShellScope(child: ProxiesPageMobile(embedded: true, group: 'proxy')),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await at(1300);
      final grid = tester.widget<GridView>(find.byType(GridView));
      expect((grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount).crossAxisCount, greaterThanOrEqualTo(3));
      expect(tester.getRect(find.byType(ProxyTile).first).left, 14);

      // 多列的每一格也写类型（名字下面一行）
      expect(find.text('SOCKS'), findsWidgets);

      await at(860);
      expect(find.byType(GridView), findsNothing);
      expect(find.byType(ListView), findsWidgets);
      // 单列和节点页一样有类型那一列
      expect(find.text('SOCKS'), findsWidgets);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('电脑上嵌在主页里的那一份只管一个代理组：没有一排标签，写着有多少个节点，有去节点页的入口', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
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
          home: const DesktopShellScope(child: ProxiesPageMobile(embedded: true, group: 'second')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 显示的是指定的那一组
    expect(find.byType(ProxyTile), findsNWidgets(2));
    expect(tester.widgetList<ProxyTile>(find.byType(ProxyTile)).map((t) => t.name), ['other-0', 'other-1']);
    // 没有一排代理组标签：别的组的名字不出现
    expect(find.text('proxy'), findsNothing);
    expect(find.byKey(const ValueKey('proxies-embedded-group')), findsOneWidget);
    // 表头写「快速切换」和一共有多少个节点，不写组名
    expect(find.text('快速切换'), findsOneWidget);
    expect(find.text('共 2 个节点'), findsOneWidget);
    expect(find.textContaining('second'), findsNothing);
    expect(find.byKey(const ValueKey('proxies-all-groups')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('proxies-all-groups')), matching: find.text('全部节点')), findsOneWidget);
    expect(find.byKey(const ValueKey('proxies-test')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  Future<void> pumpEmbedded(
    WidgetTester tester,
    String? group, {
    double width = 700,
    double textScale = 1,
    Locale locale = const Locale('zh'),
  }) async {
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
          locale: locale,
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          builder: textScale == 1
              ? null
              : (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child!,
                ),
          home: DesktopShellScope(child: ProxiesPageMobile(embedded: true, group: group)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('主页快速切换的个数：写得下就写全，写不下就整句不写，不留半截', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      proxies.groupsOverride = [
        ClientGroup(tag: 'few', type: OutboundType.selector, selectable: true, selected: 'n0', isExpand: false, items: [
          for (var i = 0; i < 4; i++) ClientGroupItem(tag: 'n$i', type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0),
        ]),
      ];
      final note = find.text('共 4 个节点');
      var shown = 0, hidden = 0;
      for (var width = 360.0; width <= 700; width += 20) {
        await pumpEmbedded(tester, 'few', width: width);
        if (note.evaluate().isEmpty) {
          hidden++;
          continue;
        }
        shown++;
        final p = tester.renderObject<RenderParagraph>(find.descendant(of: note, matching: find.byType(RichText)));
        expect(p.didExceedMaxLines, isFalse, reason: '$width 宽');
      }
      expect((shown > 0, hidden > 0), (true, true), reason: '测试的前提：两种情形都走到');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('电脑上的主页是快速切换：节点多时只列选中的和最快的 8 个，表头写清楚列的是哪些；去节点页看全部', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      proxies.groupsOverride = [
        ClientGroup(tag: 'many', type: OutboundType.selector, selectable: true, selected: 'n5', isExpand: false, items: [
          for (var i = 0; i < 12; i++)
            ClientGroupItem(tag: 'n$i', type: OutboundType.socks, urlTestTime: 1, urlTestDelay: 300 - i * 10),
        ]),
      ];
      await pumpEmbedded(tester, 'many');
      final names = tester.widgetList<ProxyTile>(find.byType(ProxyTile)).map((t) => t.name).toList();
      expect(names, ['n5', 'n11', 'n10', 'n9', 'n8', 'n7', 'n6', 'n4', 'n3']);
      final header = find.byKey(const ValueKey('proxies-embedded-group'));
      expect(find.descendant(of: header, matching: find.text('快速切换')), findsOneWidget);
      expect(find.descendant(of: header, matching: find.text('显示 9 个，共 12 个')), findsOneWidget);
      // 都没测过：写测速以后才列最快的
      proxies.groupsOverride = [
        ClientGroup(tag: 'many', type: OutboundType.selector, selectable: true, selected: 'n0', isExpand: false, items: [
          for (var i = 0; i < 12; i++) ClientGroupItem(tag: 'n$i', type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0),
        ]),
      ];
      await tester.pumpWidget(const SizedBox());
      await pumpEmbedded(tester, 'many');
      expect(find.byType(ProxyTile), findsNWidgets(9));
      expect(find.descendant(of: header, matching: find.text('测速后列出最快的 8 个 · 共 12 个')), findsOneWidget);
      // 去节点页：打开的是这一组
      addTearDown(() => proxiesFocusGroup.value = null);
      expect(find.descendant(of: find.byKey(const ValueKey('proxies-all-groups')), matching: find.text('全部节点')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  List<String> tileNames(WidgetTester tester) =>
      tester.widgetList<ProxyTile>(find.byType(ProxyTile)).map((t) => t.name).toList();

  /// 一个可以手动选的分组 many。
  ClientGroup many(String selected, List<ClientGroupItem> items) => ClientGroup(
    tag: 'many',
    type: OutboundType.selector,
    selectable: true,
    selected: selected,
    isExpand: false,
    items: items,
  );

  testWidgets('快速切换不列测速失败的节点：记录被删的、旧记录还在的都不列；选中的失败了也留着', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => latencyVerdicts.useScope(Object()));
    try {
      ClientGroupItem n(String tag, int time, int delay) =>
          ClientGroupItem(tag: tag, type: OutboundType.socks, urlTestTime: time, urlTestDelay: delay);
      proxies.groupsOverride = [
        many('sel', [
          n('sel', 7, 50),
          n('ok-0', 1, 100),
          n('ok-1', 1, 110),
          n('ok-2', 1, 120),
          // 测速失败、内核删掉了记录
          for (var i = 0; i < 4; i++) n('gone-$i', 0, 0),
          // 到点没回答、旧记录还在
          for (var i = 0; i < 3; i++) n('stale-$i', 7, 50),
          // 真正没测过
          n('untested', 0, 0),
        ]),
      ];
      await pumpEmbedded(tester, 'many');
      for (var i = 0; i < 4; i++) {
        latencyVerdicts.markNodeFailed('gone-$i');
      }
      for (var i = 0; i < 3; i++) {
        latencyVerdicts.markNodeFailed('stale-$i', recordTime: 7);
      }
      latencyVerdicts.markNodeFailed('sel', recordTime: 7);
      await tester.pumpAndSettle();
      expect(
        tileNames(tester),
        ['sel', 'ok-0', 'ok-1', 'ok-2', 'untested'],
        reason: '快速切换列出了测速失败的节点',
      );
      latencyVerdicts.useScope(Object());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('逐个测速期间快速切换的成员和顺序不变，测完再选', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      List<ClientGroup> groups(Map<String, int> delays, {String selected = 'n0'}) => [
        many(selected, [
          for (var i = 0; i < 12; i++)
            ClientGroupItem(
              tag: 'n$i',
              type: OutboundType.socks,
              urlTestTime: delays.containsKey('n$i') ? 2 : 1,
              urlTestDelay: delays['n$i'] ?? 100 + i * 10,
            ),
        ]),
      ];
      proxies.groupsOverride = groups(const {});
      await pumpEmbedded(tester, 'many');
      final before = tileNames(tester);
      expect(before, ['n0', 'n1', 'n2', 'n3', 'n4', 'n5', 'n6', 'n7', 'n8'], reason: '前提：按延迟选出 8 个');
      latencyVerdicts.beginRound();
      // 测速中途回来一个结果：原来不在列表里的 n11 变成最快
      proxies.groupsOverride = groups(const {'n11': 10});
      latencyVerdicts.tick.value++;
      await tester.pumpAndSettle();
      expect(tileNames(tester), before, reason: '测速期间快速切换的成员或顺序变了');
      latencyVerdicts.endRound();
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(tileNames(tester), ['n0', 'n11', 'n1', 'n2', 'n3', 'n4', 'n5', 'n6', 'n7'], reason: '测完没有重新选');
      // 再测一轮，期间在别处（节点页）换了一个不在列表里的节点：选中的仍要在列表里
      latencyVerdicts.beginRound();
      proxies.groupsOverride = groups(const {'n11': 10}, selected: 'n10');
      latencyVerdicts.tick.value++;
      await tester.pumpAndSettle();
      expect(tileNames(tester), contains('n10'), reason: '测速期间换了选中的节点，列表里没有它');
      latencyVerdicts.endRound();
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('逐个测速期间快速切换的表头和列表是同一次选取的结果：测完一起更新', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final header = find.byKey(const ValueKey('proxies-embedded-group'));
      Finder note(String text) => find.descendant(of: header, matching: find.text(text));
      const untested = '测速后列出最快的 8 个 · 共 12 个';
      const fastest = '显示 9 个，共 12 个';
      List<ClientGroup> groups(Map<String, int> delays, {String selected = 'n0'}) => [
        many(selected, [
          for (var i = 0; i < 12; i++)
            ClientGroupItem(
              tag: 'n$i',
              type: OutboundType.socks,
              urlTestTime: delays.containsKey('n$i') ? 2 : 0,
              urlTestDelay: delays['n$i'] ?? 0,
            ),
        ]),
      ];
      // 除了选中的都没测过
      proxies.groupsOverride = groups(const {});
      await pumpEmbedded(tester, 'many');
      final before = tileNames(tester);
      expect(note(untested), findsOneWidget, reason: '前提：都没测过时写测速后才列最快的');
      latencyVerdicts.beginRound();
      // 测速中途，列表外的 n11 先回来结果
      proxies.groupsOverride = groups(const {'n11': 10});
      latencyVerdicts.tick.value++;
      await tester.pumpAndSettle();
      expect(tileNames(tester), before, reason: '前提：测速期间列表的成员不变');
      expect(note(untested), findsOneWidget, reason: '测速期间表头按最新结果改了说法，和没变的列表对不上');
      latencyVerdicts.endRound();
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(note(fastest), findsOneWidget, reason: '测完表头没有跟着重新选取更新');
      expect(tileNames(tester), contains('n11'), reason: '测完没有重新选');
      // 再测一轮：n11 测速失败、记录被删，同时在别处换选了列表外的 n10，重新选取，表头跟着这次选取
      latencyVerdicts.beginRound();
      proxies.groupsOverride = groups(const {}, selected: 'n10');
      latencyVerdicts.tick.value++;
      await tester.pumpAndSettle();
      expect(tileNames(tester), contains('n10'), reason: '测速期间换了选中的节点，列表里没有它');
      expect(note(untested), findsOneWidget, reason: '测速期间重新选取了，表头没有跟着这次选取');
      latencyVerdicts.endRound();
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('第一次建快速切换就在逐个测速中：表头和列表用这一次现选的结果', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      proxies.groupsOverride = [
        many('n0', [
          for (var i = 0; i < 12; i++)
            ClientGroupItem(
              tag: 'n$i',
              type: OutboundType.socks,
              urlTestTime: i == 11 ? 2 : 0,
              urlTestDelay: i == 11 ? 10 : 0,
            ),
        ]),
      ];
      latencyVerdicts.beginRound();
      await pumpEmbedded(tester, 'many');
      final header = find.byKey(const ValueKey('proxies-embedded-group'));
      expect(find.descendant(of: header, matching: find.text('显示 9 个，共 12 个')), findsOneWidget);
      expect(tileNames(tester).take(2), ['n0', 'n11']);
      latencyVerdicts.endRound();
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('快速切换的表头：窗口最小、英文、字号放大时不溢出，「测速」和「全部节点」都在', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      proxies.groupsOverride = [
        many('n0', [
          for (var i = 0; i < 12; i++)
            ClientGroupItem(tag: 'n$i', type: OutboundType.socks, urlTestTime: 1, urlTestDelay: 100 + i),
        ]),
      ];
      await pumpEmbedded(tester, 'many', width: 520, textScale: 1.8, locale: const Locale('en'));
      expect(tester.takeException(), isNull, reason: '表头在放大文字下溢出');
      expect(find.byKey(const ValueKey('proxies-test')), findsOneWidget);
      expect(find.byKey(const ValueKey('proxies-all-groups')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('快速切换的表头：除了选中的没有可用的测速结果时，写测速后才列最快的', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => latencyVerdicts.useScope(Object()));
    try {
      final header = find.byKey(const ValueKey('proxies-embedded-group'));
      // 只有选中的那个测过
      proxies.groupsOverride = [
        many('n0', [
          for (var i = 0; i < 12; i++)
            ClientGroupItem(
              tag: 'n$i',
              type: OutboundType.socks,
              urlTestTime: i == 0 ? 1 : 0,
              urlTestDelay: i == 0 ? 100 : 0,
            ),
        ]),
      ];
      await pumpEmbedded(tester, 'many');
      expect(
        find.descendant(of: header, matching: find.text('测速后列出最快的 8 个 · 共 12 个')),
        findsOneWidget,
        reason: '只有选中的有测速结果，表头却说列的是最快的',
      );
      // 其余都测速失败（旧记录还在）：也不算可用的结果
      proxies.groupsOverride = [
        many('n0', [
          for (var i = 0; i < 12; i++)
            ClientGroupItem(tag: 'n$i', type: OutboundType.socks, urlTestTime: i == 0 ? 1 : 3, urlTestDelay: 100 + i),
        ]),
      ];
      for (var i = 1; i < 12; i++) {
        latencyVerdicts.markNodeFailed('n$i', recordTime: 3);
      }
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: header, matching: find.text('测速后列出最快的 8 个 · 共 12 个')),
        findsOneWidget,
        reason: '其余都测速失败，表头却说列的是最快的',
      );
      latencyVerdicts.useScope(Object());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('嵌入的那一份拿不到要显示的代理组（直连、默认出站不是分组）：不显示别的组，也没有测速', (tester) async {
    for (final group in [null, 'not-a-group']) {
      await pumpEmbedded(tester, group);
      expect(find.byType(ProxyTile), findsNothing, reason: '$group');
      expect(find.byKey(const ValueKey('proxies-test')), findsNothing, reason: '$group');
      expect(find.byKey(const ValueKey('proxies-embedded-group')), findsNothing, reason: '$group');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('嵌入的那一份建好以后（帧末也算）不拿走「打开哪个代理组」的请求', (tester) async {
    addTearDown(() => proxiesFocusGroup.value = null);
    proxiesFocusGroup.value = 'second';
    await pumpEmbedded(tester, 'proxy');
    expect(proxiesFocusGroup.value, 'second');
  });

  test('手机和平板：双列只看字号（默认字号下再窄的手机也是双列）；电脑：看这一列实际多宽', () {
    expect(proxiesUseGrid(textScale: 1.0, columnWidth: 140, desktop: false), isTrue);
    expect(proxiesUseGrid(textScale: 1.15, columnWidth: 300, desktop: false), isFalse);
    expect(proxiesUseGrid(textScale: 1.5, columnWidth: 300, desktop: true), isTrue);
    expect(proxiesUseGrid(textScale: 1.0, columnWidth: 120, desktop: true), isFalse);
  });

  ClientGroupItem it(String tag, String type) => ClientGroupItem(tag: tag, type: type, urlTestTime: 0, urlTestDelay: 0);

  testWidgets('主页里的节点列表：表头只写「节点 · 几个」，不写组名和协议；行里写类型（节点写协议，嵌套的组写它现在用的节点）；嵌套的组行尾有去看它的入口，节点没有', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      proxies.groupsOverride = [
        ClientGroup(tag: 'mix', type: OutboundType.selector, selectable: true, selected: 'auto', isExpand: false,
            items: [it('auto', OutboundType.urltest), it('node-0', OutboundType.socks)]),
        ClientGroup(tag: 'auto', type: OutboundType.urltest, selectable: false, selected: 'node-0', isExpand: false,
            items: [it('node-0', OutboundType.socks)]),
      ];
      await pumpEmbedded(tester, 'mix');
      final header = find.byKey(const ValueKey('proxies-embedded-group'));
      // 代理组和节点分成两段，各有一个小标题；组在前
      final groupsCaption = find.byKey(const ValueKey('proxies-section-groups'));
      final nodesCaption = find.byKey(const ValueKey('proxies-section-nodes'));
      expect(tester.widget<Text>(groupsCaption).data, '代理组');
      expect(tester.widget<Text>(nodesCaption).data, '节点');
      expect(tester.getRect(groupsCaption).bottom, lessThanOrEqualTo(tester.getRect(find.text('auto')).top));
      expect(tester.getRect(find.text('auto')).bottom, lessThanOrEqualTo(tester.getRect(nodesCaption).top));
      expect(
        tester.getRect(nodesCaption).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('node-0', findRichText: true)).top),
      );
      // 实际在用的那一行，看得见的字里也写「正在使用」（不只是一个小圆点）
      expect(find.textContaining('正在使用', findRichText: true), findsOneWidget);
      // 只数节点：嵌套的组不算
      expect(find.descendant(of: header, matching: find.text('共 1 个节点')), findsOneWidget);
      expect(find.descendant(of: header, matching: find.text('默认代理组')), findsNothing);
      expect(find.descendant(of: header, matching: find.text('mix')), findsNothing);
      // 手动选择是平常的情形，不写；自动选择才写（它决定了下面的行能不能点）
      expect(find.descendant(of: header, matching: find.text('手动选择')), findsNothing);
      // 行里写类型，和节点页一样；列头不写
      expect(find.text('类型'), findsNothing);
      // 只剩名字和延迟两样，不要列头那一行（节点页有三栏，照常有列头）
      expect(find.text('名称'), findsNothing);
      expect(find.text('延迟'), findsNothing);
      expect(find.text('→ node-0'), findsOneWidget);
      expect(find.text('SOCKS'), findsOneWidget);
      final tiles = tester.widgetList<ProxyTile>(find.byType(ProxyTile)).toList();
      expect(tiles.map((t) => t.name), ['auto', 'node-0']);
      // 主页里选中的组不写「→ 落到的节点」：状态带已经写了是哪个节点、经哪个组选的
      expect(tiles[0].selected, isTrue);
      expect(tiles[0].via, isNull);
      // 实际在用的那个节点（选中的组落到的）有一个标记，读屏也读得到；别的行没有
      expect(tiles.where((t) => t.inUse).map((t) => t.name), ['node-0']);
      expect(find.bySemanticsLabel(RegExp('node-0.*正在使用')), findsOneWidget);
      expect(find.byKey(const ValueKey('proxy-in-use')), findsOneWidget);
      expect(tiles[0].isGroup, isTrue);
      expect(tiles[1].type, 'SOCKS');
      expect(tiles[1].isGroup, isFalse);
      expect(find.byKey(const ValueKey('proxy-open-auto')), findsOneWidget);
      expect(find.byKey(const ValueKey('proxy-open-node-0')), findsNothing);
      // 读屏读得到这个入口，名称里带组名
      expect(find.bySemanticsLabel(RegExp('查看 auto 里的节点')), findsOneWidget);
      // 点入口：告诉节点页打开那个组
      await tester.tap(find.byKey(const ValueKey('proxy-open-auto')));
      expect(proxiesFocusGroup.value, 'auto');
      proxiesFocusGroup.value = null;
      // 点这一行本身仍是「让这个组走它」
      await tester.tap(find.text('node-0', findRichText: true));
      expect(proxies.picked, [('mix', 'node-0')]);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('嵌套的组名字里有「自动选择」：类型那一栏不再写一遍', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      proxies.groupsOverride = [
        ClientGroup(tag: 'mix', type: OutboundType.selector, selectable: true, selected: 'node-0', isExpand: false,
            items: [it('♻️ 自动选择', OutboundType.urltest), it('node-0', OutboundType.socks)]),
        ClientGroup(tag: '♻️ 自动选择', type: OutboundType.urltest, selectable: false, selected: 'node-0', isExpand: false,
            items: [it('node-0', OutboundType.socks)]),
      ];
      await pumpEmbedded(tester, 'mix');
      expect(find.textContaining('自动选择', findRichText: true), findsOneWidget);
      expect(find.text('SOCKS'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('嵌套的组行尾的入口：点哪一行的，请求打开的就是哪个组（两个嵌套的组各点一次，组名各是各的）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => proxiesFocusGroup.value = null);
    try {
      proxies.groupsOverride = [
        ClientGroup(tag: 'mix', type: OutboundType.selector, selectable: true, selected: 'node-0', isExpand: false,
            items: [it('auto', OutboundType.urltest), it('manual', OutboundType.selector), it('node-0', OutboundType.socks)]),
        ClientGroup(tag: 'auto', type: OutboundType.urltest, selectable: false, selected: 'node-0', isExpand: false,
            items: [it('node-0', OutboundType.socks)]),
        ClientGroup(tag: 'manual', type: OutboundType.selector, selectable: true, selected: 'node-0', isExpand: false,
            items: [it('node-0', OutboundType.socks)]),
      ];
      await pumpEmbedded(tester, 'mix');
      final requested = <String?>[];
      void record() => requested.add(proxiesFocusGroup.value);
      proxiesFocusGroup.addListener(record);
      addTearDown(() => proxiesFocusGroup.removeListener(record));

      expect(proxiesFocusGroup.value, isNull);
      await tester.tap(find.byKey(const ValueKey('proxy-open-manual')));
      expect(proxiesFocusGroup.value, 'manual');
      await tester.tap(find.byKey(const ValueKey('proxy-open-auto')));
      expect(proxiesFocusGroup.value, 'auto');
      expect(requested, ['manual', 'auto'], reason: '每点一次发一次请求，组名是那一行自己的');
      // 入口不是「让这一组走它」：没有选节点
      expect(proxies.picked, isEmpty);
      // 入口的读屏名称里带的也是各自的组名
      expect(find.bySemanticsLabel(RegExp('查看 manual 里的节点')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('查看 auto 里的节点')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('默认组自己是自动选择：表头写「自动选择」，有一句不能手动选的说明，行不能点', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      proxies.groupsOverride = [
        ClientGroup(tag: 'auto', type: OutboundType.urltest, selectable: false, selected: 'node-0', isExpand: false,
            items: [it('node-0', OutboundType.socks), it('node-1', OutboundType.socks)]),
      ];
      await pumpEmbedded(tester, 'auto');
      final header = find.byKey(const ValueKey('proxies-embedded-group'));
      expect(find.descendant(of: header, matching: find.text('自动选择')), findsOneWidget);
      expect(find.byKey(const ValueKey('auto-group-note')), findsOneWidget);
      // 行标成「不能选」（鼠标移上去不变色），但仍能聚焦、点了让那句说明晃一下，不换节点
      for (final t in tester.widgetList<ProxyTile>(find.byType(ProxyTile))) {
        expect(t.inert, isTrue, reason: t.name);
        expect(t.onTap, isNotNull, reason: t.name);
      }
      await tester.tap(find.text('node-1'), warnIfMissed: false);
      expect(proxies.picked, isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('主页里的节点列表表头：窗口很窄、字号放大、带「自动选择」的标记时不溢出', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      proxies.groupsOverride = [
        ClientGroup(tag: '一个名字特别特别长的默认代理组用来撑开表头', type: OutboundType.urltest, selectable: false, selected: 'node-0', isExpand: false,
            items: [for (var i = 0; i < 120; i++) it('node-$i', OutboundType.socks)]),
      ];
      for (final width in [360.0, 440.0, 520.0]) {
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
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
                child: child!,
              ),
              home: const DesktopShellScope(
                child: ProxiesPageMobile(embedded: true, group: '一个名字特别特别长的默认代理组用来撑开表头'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '宽 $width');
        await tester.pumpWidget(const SizedBox());
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

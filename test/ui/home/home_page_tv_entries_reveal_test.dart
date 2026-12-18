import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/home_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_grow_helper.dart';
import '../../helpers/tv_mode_helper.dart';

/// 电视主屏右边一列（节点、订阅、设置）放不下时的滚动：焦点走到哪一行，整行连同放大的那一点
/// 都在滚动区域里；放得下时不滚。
void main() {
  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;
  const power = 'tv-power-button';
  const node = 'tv-home-node';
  const sub = 'tv-home-sub';
  const add = 'tv-home-add-sub';
  const settings = 'tv-home-settings';

  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });

  /// 走完焦点放大的动画（次数有限）
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pumpHome(
    WidgetTester tester, {
    required Size size,
    required double textScale,
    required Locale locale,
    int profileId = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(resetTvMode);
    await setTvMode(true);

    final vpn = _ConnectedVpnBloc();
    addTearDown(vpn.close);
    final profile = ProfileCubit(vpnBloc: vpn, initialProfileId: profileId);
    addTearDown(profile.close);
    final items = _LoadedItems();
    addTearDown(items.close);
    final groups = _OneGroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: items);
    addTearDown(groups.close);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpn),
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<SubscriptionItemCubit>.value(value: items),
          BlocProvider<GroupCubit>.value(value: groups),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: const TvFocusScope(activeKey: 0, child: HomePage()),
        ),
      ),
    );
    await settle(tester);
  }

  /// 拿着焦点的是 [key] 这一项（各行的 key 在整行上，焦点在行里面那块底上）
  void expectFocused(WidgetTester tester, String key) {
    final self = find.byKey(ValueKey(key));
    final surface = find.descendant(of: self, matching: find.byType(TvSurface));
    final target = tester.element(surface.evaluate().isEmpty ? self : surface.first);
    expect(Focus.of(target).hasFocus, isTrue, reason: '焦点应该在 $key 上');
  }

  ScrollPosition entries(WidgetTester tester) =>
      Scrollable.of(tester.element(find.byKey(const ValueKey(settings)))).position;

  /// 依次按键；每按一下，焦点都应该在写明的那一项上，右边的行还要整行露出来
  Future<void> walk(WidgetTester tester, List<(LogicalKeyboardKey, String)> steps) async {
    for (final (key, target) in steps) {
      await tester.sendKeyEvent(key);
      await settle(tester);
      expectFocused(tester, target);
      if (target != power) expectNotClipped(tester, find.byKey(ValueKey(target)));
    }
  }

  const route = [
    (right, node),
    (down, sub),
    (down, settings),
    (up, sub),
    (up, node),
    (down, sub),
    (down, settings),
    (left, power),
    (right, node),
  ];

  for (final locale in S.supportedLocales) {
    testWidgets('右边一列放不下（$locale）：从电源键按 →、按 ↑↓ 走到的每一行都整行露出来', (tester) async {
      await pumpHome(tester, size: const Size(853, 480), textScale: 2, locale: locale);
      expectFocused(tester, power);
      expect(entries(tester).maxScrollExtent, greaterThan(0), reason: '一列放得下，测不出滚动');
      await walk(tester, route);
    });

    testWidgets('右边一列放不下（$locale）：走到设置以后按 ←、再按 →，节点行整行露出来', (tester) async {
      await pumpHome(tester, size: const Size(853, 480), textScale: 2, locale: locale);
      await tester.sendKeyEvent(right);
      await settle(tester);
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(down);
        await settle(tester);
      }
      expectFocused(tester, settings);
      expect(entries(tester).pixels, greaterThan(0));
      await walk(tester, [(left, power), (right, node)]);
    });

    testWidgets('没有订阅（$locale）：焦点在「添加订阅」上；画布矮到放不下时，它和设置行也都整行露出来', (tester) async {
      // 853×480 放得下；320 高时放不下
      for (final (height, scrolls) in [(480.0, false), (320.0, true)]) {
        await pumpHome(tester, size: Size(853, height), textScale: 2, locale: locale, profileId: 0);
        expect(entries(tester).maxScrollExtent, scrolls ? greaterThan(0) : 0);
        expectFocused(tester, add);
        expectNotClipped(tester, find.byKey(const ValueKey(add)));
        await walk(tester, [(down, settings), (up, add), (down, settings)]);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('右边一列放得下（$locale）：走同样的路，一直不滚', (tester) async {
      await pumpHome(tester, size: const Size(960, 540), textScale: 1, locale: locale);
      expect(entries(tester).maxScrollExtent, 0);
      final before = [for (final key in [node, sub, settings]) tester.getRect(find.byKey(ValueKey(key)))];
      for (final step in route) {
        await walk(tester, [step]);
        expect(entries(tester).pixels, 0);
      }
      expect([for (final key in [node, sub, settings]) tester.getRect(find.byKey(ValueKey(key)))], before);
    });
  }
}

/// 一直是已连接
class _ConnectedVpnBloc extends VpnBloc {
  _ConnectedVpnBloc() : super(singBox: NoopFlutterSingBox());

  @override
  VpnState get state => const VpnState(proxyState: ProxyStarted());
}

/// 订阅读数已经加载好：剩余流量和到期两格都有数
class _LoadedItems extends SubscriptionItemCubit {
  static final SubscriptionItemsState _fixed = SubscriptionItemsState(
    items: {
      1: SubscriptionItemEntry(
        profile: ProfileEntry(
          id: 1,
          userOrder: 1,
          name: '示例订阅',
          url: 'https://example.com/sub',
          lastUpdated: DateTime(2030),
          outboundsCount: 12,
          uploadBytes: 1 << 30,
          downloadBytes: 9 << 30,
          totalBytes: 100 << 30,
          expireAt: DateTime(2031).millisecondsSinceEpoch ~/ 1000,
        ),
        syncStatus: SyncStatus.success,
      ),
    },
  );

  @override
  SubscriptionItemsState get state => _fixed;

  @override
  Future<void> ensureLoaded(int profileId) async {}
}

/// 一个组，正在用 node-a
class _OneGroupCubit extends GroupCubit {
  _OneGroupCubit({super.vpnBloc, super.profileCubit, super.subscriptionItemCubit});

  static final GroupState _fixed = GroupState(
    defaultGroup: 'proxy',
    groups: [
      ClientGroup(
        tag: 'proxy',
        type: 'selector',
        selectable: true,
        selected: 'node-a',
        isExpand: true,
        items: [ClientGroupItem(tag: 'node-a', type: 'vmess', urlTestTime: 1, urlTestDelay: 88)],
      ),
    ],
  );

  @override
  GroupState get state => _fixed;
}

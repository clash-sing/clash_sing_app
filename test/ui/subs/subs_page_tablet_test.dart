import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/subs/mobile/subs_page_mobile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:drift/native.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/recording_vpn_bloc.dart';
import 'subs_page_tv_harness.dart' show FakeItemCubit, FakeSubsCubit;

/// 记下更新了哪几个订阅，不去下载。
class _Items extends FakeItemCubit {
  final synced = <int>[];

  @override
  Future<bool> sync(int profileId, {bool silent = false, bool rerunIfInFlight = false, bool toast = true}) async {
    synced.add(profileId);
    return true;
  }
}

/// 记下换到了哪几个订阅。
class _Subs extends FakeSubsCubit {
  _Subs(super.ids);

  final selected = <int>[];

  @override
  void select(int profileId) => selected.add(profileId);
}

/// [router] 给了就用它排页面，不用 [home]。
Future<({RecordingVpnBloc vpn, _Items items, _Subs subs})> pumpSubsTablet(
  WidgetTester tester,
  Size size, {
  required List<int> ids,
  Widget home = const DesktopShellScope(child: SubsPageMobile()),
  GoRouter? router,
}) async {
  SettingsStorage.mockInit();
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  late final AppDatabase db;
  await tester.runAsync(() async {
    db = AppDatabase(NativeDatabase.memory());
    final profiles = ProfileRepository(db: db);
    await profiles.ready;
    sl.registerSingleton<ProfileRepository>(profiles);
  });
  addTearDown(() async {
    sl.reset();
    await db.close();
  });
  final vpn = RecordingVpnBloc();
  addTearDown(vpn.close);
  final profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
  addTearDown(profile.close);
  final items = _Items();
  addTearDown(items.close);
  for (final id in ids) {
    items.putName(id, '示例订阅 $id');
  }
  final subs = _Subs(ids);
  addTearDown(subs.close);
  const localizationsDelegates = [S.delegate, ...GlobalMaterialLocalizations.delegates];
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<VpnBloc>.value(value: vpn),
        BlocProvider<ProfileCubit>.value(value: profile),
        BlocProvider<SubscriptionItemCubit>.value(value: items),
        BlocProvider<SubsCubit>.value(value: subs),
      ],
      child: router != null
          ? MaterialApp.router(
              theme: lightTheme,
              locale: const Locale('zh'),
              localizationsDelegates: localizationsDelegates,
              supportedLocales: S.supportedLocales,
              routerConfig: router,
            )
          : MaterialApp(
              theme: lightTheme,
              locale: const Locale('zh'),
              localizationsDelegates: localizationsDelegates,
              supportedLocales: S.supportedLocales,
              home: home,
            ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  return (vpn: vpn, items: items, subs: subs);
}

/// 主框架（按窗口宽度走底部栏或侧栏）里的订阅页，别的分支是空页面；编辑页只写出是哪个订阅。
GoRouter shellRouter() {
  final router = GoRouter(
    initialLocation: AppRouter.subs,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainPage(navigationShell: shell),
        branches: [
          for (final path in [AppRouter.home, AppRouter.proxies, AppRouter.subs, AppRouter.appendRules, AppRouter.settings])
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: path,
                  builder: (c, s) => path == AppRouter.subs ? const SubsPageMobile() : const Scaffold(),
                ),
              ],
            ),
        ],
      ),
      GoRoute(
        path: AppRouter.editSub,
        builder: (c, s) => Scaffold(body: Text('编辑 ${s.pathParameters['id']} ${s.extra}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  return router;
}

/// 平板（触控、带侧栏的框架）上的订阅页。
void main() {
  Finder item(int id) => find.byWidgetPredicate((w) => w is SubscriptionItem && w.profileId == id);

  testWidgets('横屏：两个以上的订阅排两栏，从左到右、从上到下', (tester) async {
    await pumpSubsTablet(tester, const Size(1064, 752), ids: [1, 2, 3]);
    final a = tester.getRect(item(1)), b = tester.getRect(item(2)), c = tester.getRect(item(3));
    expect(b.top, a.top);
    expect(b.left, greaterThan(a.right));
    expect(c.left, a.left);
    expect(c.top, greaterThan(a.bottom));
    expect(a.width, b.width);
    expect(b.right, 1064 - 14);
  });

  testWidgets('横屏、只有一个订阅：一栏，最宽 640', (tester) async {
    await pumpSubsTablet(tester, const Size(1064, 752), ids: [1]);
    expect(tester.getRect(item(1)).right, lessThanOrEqualTo(640));
    expect(tester.getRect(item(1)).width, greaterThan(600));
    // 标题行上的按钮和卡片右边对齐，不留在屏幕最右边
    expect(tester.getRect(find.widgetWithIcon(RoundIconButton, CsIcons.add)).right, lessThanOrEqualTo(640));
  });

  testWidgets('横屏、页面区够宽但一侧有挖孔，排不下两栏：标题行的按钮和卡片右边对齐', (tester) async {
    tester.view.padding = const FakeViewPadding(right: 40);
    await pumpSubsTablet(tester, const Size(716, 412), ids: [1, 2]);
    expect(tester.getRect(item(2)).top, greaterThan(tester.getRect(item(1)).bottom), reason: '前提：一栏');
    expect(tester.getRect(find.widgetWithIcon(RoundIconButton, CsIcons.add)).right, lessThanOrEqualTo(640));
  });

  testWidgets('竖屏：一栏', (tester) async {
    await pumpSubsTablet(tester, const Size(584, 1232), ids: [1, 2]);
    expect(tester.getRect(item(2)).top, greaterThan(tester.getRect(item(1)).bottom));
  });

  ScrollPosition position(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(of: find.byType(SubsPageMobile), matching: find.byType(Scrollable)).first,
      )
      .position;

  testWidgets('两栏换成一栏再换回来：滚动位置不丢', (tester) async {
    await pumpSubsTablet(tester, const Size(1064, 752), ids: [for (var i = 1; i <= 30; i++) i]);
    position(tester).jumpTo(200);
    await tester.pumpAndSettle();
    expect(tester.getRect(item(2)).top, tester.getRect(item(1)).top);

    tester.view.physicalSize = const Size(640, 752);
    await tester.pumpAndSettle();
    expect(position(tester).pixels, 200, reason: '换成一栏以后滚动位置丢了');

    tester.view.physicalSize = const Size(1064, 752);
    await tester.pumpAndSettle();
    expect(tester.getRect(item(2)).top, tester.getRect(item(1)).top);
    expect(position(tester).pixels, 200, reason: '换回两栏以后滚动位置丢了');
  });

  testWidgets('弹出键盘：仍是两栏，滚动位置不变', (tester) async {
    await pumpSubsTablet(tester, const Size(1064, 752), ids: [for (var i = 1; i <= 30; i++) i]);
    position(tester).jumpTo(200);
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.getRect(item(2)).top, tester.getRect(item(1)).top);
    expect(position(tester).pixels, 200);
  });

  testWidgets('手机竖屏转到带侧栏的框架再转回来：滚动位置不丢', (tester) async {
    final sidebar = ValueNotifier(false);
    addTearDown(sidebar.dispose);
    final page = GlobalKey();
    await pumpSubsTablet(
      tester,
      const Size(390, 752),
      ids: [for (var i = 1; i <= 30; i++) i],
      home: ValueListenableBuilder<bool>(
        valueListenable: sidebar,
        builder: (context, on, _) {
          final child = SubsPageMobile(key: page);
          return on ? DesktopShellScope(child: child) : MobileShellScope(child: child);
        },
      ),
    );
    position(tester).jumpTo(200);
    await tester.pumpAndSettle();

    sidebar.value = true;
    tester.view.physicalSize = const Size(644, 372);
    await tester.pumpAndSettle();
    expect(position(tester).pixels, 200, reason: '转到横屏以后滚动位置丢了');

    sidebar.value = false;
    tester.view.physicalSize = const Size(390, 752);
    await tester.pumpAndSettle();
    expect(position(tester).pixels, 200, reason: '转回竖屏以后滚动位置丢了');
  });

  BorderRadius radius(WidgetTester tester, int id) => tester.widget<SubscriptionItem>(item(id)).radius;
  const big = Radius.circular(Tiles.outer), small = Radius.circular(Tiles.inner);

  testWidgets('两栏、文字从右到左：第一块在右边，四个大圆角仍在整组的外圈', (tester) async {
    await pumpSubsTablet(
      tester,
      const Size(1064, 752),
      ids: [1, 2, 3, 4],
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: DesktopShellScope(child: SubsPageMobile()),
      ),
    );
    expect(tester.getRect(item(1)).left, greaterThan(tester.getRect(item(2)).right));
    expect(radius(tester, 1), const BorderRadius.only(topLeft: small, topRight: big, bottomLeft: small, bottomRight: small),
        reason: '右上那一块的大圆角朝着中缝');
    expect(radius(tester, 2), const BorderRadius.only(topLeft: big, topRight: small, bottomLeft: small, bottomRight: small));
    expect(radius(tester, 3), const BorderRadius.only(topLeft: small, topRight: small, bottomLeft: small, bottomRight: big));
    expect(radius(tester, 4), const BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: small));
  });

  testWidgets('两栏、文字从右到左、订阅数是奇数：两栏各自的最后一块朝外的角是大圆角', (tester) async {
    await pumpSubsTablet(
      tester,
      const Size(1064, 752),
      ids: [1, 2, 3],
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: DesktopShellScope(child: SubsPageMobile()),
      ),
    );
    expect(radius(tester, 2), const BorderRadius.only(topLeft: big, topRight: small, bottomLeft: big, bottomRight: small));
    expect(radius(tester, 3), const BorderRadius.only(topLeft: small, topRight: small, bottomLeft: small, bottomRight: big));
  });

  testWidgets('两栏、文字从左到右：四个大圆角在整组的外圈', (tester) async {
    await pumpSubsTablet(tester, const Size(1064, 752), ids: [1, 2, 3, 4]);
    expect(radius(tester, 1), const BorderRadius.only(topLeft: big, topRight: small, bottomLeft: small, bottomRight: small));
    expect(radius(tester, 2), const BorderRadius.only(topLeft: small, topRight: big, bottomLeft: small, bottomRight: small));
    expect(radius(tester, 3), const BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: small));
    expect(radius(tester, 4), const BorderRadius.only(topLeft: small, topRight: small, bottomLeft: small, bottomRight: big));
  });

  Future<void> openSheet(WidgetTester tester, int id) async {
    await tester.tap(find.descendant(of: item(id), matching: find.byKey(const ValueKey('subscription_more'))));
    await tester.pumpAndSettle();
    expect(find.text('删除订阅'), findsOneWidget);
  }

  Future<void> resize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  final confirm = find.byKey(const ValueKey('confirm-ok'));

  testWidgets('操作面板开着时两栏换成一栏：「删除」照常打开确认框，确认后删除', (tester) async {
    final rig = await pumpSubsTablet(tester, const Size(1064, 752), ids: [1, 2]);
    await openSheet(tester, 2);
    await resize(tester, const Size(640, 752));
    await tester.tap(find.text('删除订阅'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '换栏以后点「删除」抛了异常');
    expect(confirm, findsOneWidget);
    expect(find.textContaining('删除「'), findsOneWidget, reason: '标题写着删哪一个');
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(rig.subs.deleted, [2]);
  });

  testWidgets('删除的确认框开着时两栏换成一栏：确认后仍删除', (tester) async {
    final rig = await pumpSubsTablet(tester, const Size(1064, 752), ids: [1, 2]);
    await openSheet(tester, 2);
    await tester.tap(find.text('删除订阅'));
    await tester.pumpAndSettle();
    await resize(tester, const Size(640, 752));
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(rig.subs.deleted, [2], reason: '换栏以后确认了却没有删除');
  });

  testWidgets('操作面板开着时两栏换成一栏：「更新订阅」照常发起更新', (tester) async {
    final rig = await pumpSubsTablet(tester, const Size(1064, 752), ids: [1, 2]);
    await openSheet(tester, 2);
    await resize(tester, const Size(640, 752));
    await tester.tap(find.text('更新订阅'));
    await tester.pumpAndSettle();
    expect(rig.items.synced, [2], reason: '换栏以后点「更新订阅」没有反应');
  });

  testWidgets('操作面板开着时两栏换成一栏：「编辑订阅」照常打开编辑页', (tester) async {
    // 窗口 900 宽时页面区放不下两栏，仍是带侧栏的框架
    await pumpSubsTablet(tester, const Size(1280, 752), ids: [1, 2], router: shellRouter());
    expect(tester.getRect(item(2)).top, tester.getRect(item(1)).top);
    await openSheet(tester, 2);
    await resize(tester, const Size(900, 752));
    await tester.tap(find.text('编辑订阅'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '换栏以后点「编辑订阅」抛了异常');
    expect(find.text('编辑 2 ${AppRouter.fromSubscriptionsPage}'), findsOneWidget);
  });

  testWidgets('操作面板开着时手机框架换成带侧栏的框架：更新、编辑、删除照常', (tester) async {
    const phone = Size(600, 752), tablet = Size(1280, 752);
    final rig = await pumpSubsTablet(tester, phone, ids: [1, 2], router: shellRouter());
    await openSheet(tester, 2);
    await resize(tester, tablet);
    await tester.tap(find.text('更新订阅'));
    await tester.pumpAndSettle();
    expect(rig.items.synced, [2], reason: '换框架以后点「更新订阅」没有反应');

    await openSheet(tester, 2);
    await resize(tester, phone);
    await tester.tap(find.text('删除订阅'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await resize(tester, tablet);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(rig.subs.deleted, [2], reason: '换框架以后确认了却没有删除');

    await openSheet(tester, 1);
    await resize(tester, phone);
    await tester.tap(find.text('编辑订阅'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('编辑 1 ${AppRouter.fromSubscriptionsPage}'), findsOneWidget);
  });

  testWidgets('换订阅的确认框开着时两栏换成一栏：确认后仍换订阅', (tester) async {
    final rig = await pumpSubsTablet(tester, const Size(1064, 752), ids: [1, 2]);
    rig.vpn.push(const VpnState(proxyState: ProxyStarted()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('示例订阅 2'));
    await tester.pumpAndSettle();
    expect(confirm, findsOneWidget);
    await resize(tester, const Size(640, 752));
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(rig.subs.selected, [2]);
  });
}
